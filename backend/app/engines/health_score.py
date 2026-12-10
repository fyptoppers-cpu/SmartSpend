"""Spending Health Score engine (FR-22, SRDS §5.6.3). Pure function: no DB, no I/O, no clock.

    HS = 100 × (0.35·B + 0.25·S + 0.20·T + 0.20·(1 − A))

    B = clamp(1 − Σ max(0, spent_c − limit_c) / max(totalBudget, 1), 0, 1)
    S = clamp((max(0, income − monthSpend) / income) / 0.20, 0, 1);   income = 0 → S = 0
    T = clamp(1 − max(0, (predicted − lastMonth) / lastMonth), 0, 1); lastMonth = 0 → T = 1
    A = anomalous / total_txns;                                       total_txns = 0 → A = 0

Band: score ≥ 70 GREEN · 40 ≤ score < 70 YELLOW · < 40 RED (on the 2-dp score).
All math is Decimal. Components are clamped, then rounded to 4 dp; the score is rounded to 2 dp
(ROUND_HALF_UP). Weights and thresholds are fixed by the spec: do not change them.
"""
from __future__ import annotations

from dataclasses import dataclass
from decimal import ROUND_HALF_UP, Decimal, localcontext

WEIGHTS: dict[str, Decimal] = {
    "budget": Decimal("0.35"),
    "savings": Decimal("0.25"),
    "trend": Decimal("0.20"),
    "anomaly": Decimal("0.20"),
}
SAVINGS_TARGET = Decimal("0.20")
GREEN_MIN = Decimal("70")
YELLOW_MIN = Decimal("40")
MAX_MESSAGES = 4

_ZERO = Decimal("0")
_ONE = Decimal("1")
_HUNDRED = Decimal("100")
_Q4 = Decimal("0.0001")
_Q2 = Decimal("0.01")
_Q1 = Decimal("0.1")
_ORDER = ("budget", "savings", "trend", "anomaly")  # tie-break order for messages / weakest


@dataclass(frozen=True)
class BudgetInput:
    category: str
    limit: Decimal
    spent: Decimal


@dataclass(frozen=True)
class HealthResult:
    b: Decimal
    s: Decimal
    t: Decimal
    a: Decimal
    score: Decimal
    band: str
    explanation: dict


def _clamp(x: Decimal) -> Decimal:
    return max(_ZERO, min(_ONE, x))


def _q4(x: Decimal) -> Decimal:
    return x.quantize(_Q4, rounding=ROUND_HALF_UP)


def _q2(x: Decimal) -> Decimal:
    return x.quantize(_Q2, rounding=ROUND_HALF_UP)


def _money(x: Decimal) -> str:
    return f"PKR {_q2(x):,.2f}"


def _pct(fraction: Decimal) -> str:
    """0.125 -> '12.5%', 0.12 -> '12%'."""
    p = (fraction * _HUNDRED).quantize(_Q1, rounding=ROUND_HALF_UP)
    text = f"{p:f}"
    return (text[:-2] if text.endswith(".0") else text) + "%"


def _check_money(name: str, value: Decimal) -> None:
    if not isinstance(value, Decimal):
        raise TypeError(f"{name} must be Decimal, got {type(value).__name__}")
    if not value.is_finite():
        raise ValueError(f"{name} must be a finite number")
    if value < 0:
        raise ValueError(f"{name} must not be negative")


def _check_count(name: str, value: int) -> None:
    if not isinstance(value, int) or isinstance(value, bool):
        raise TypeError(f"{name} must be int, got {type(value).__name__}")
    if value < 0:
        raise ValueError(f"{name} must not be negative")


def band_for(score: Decimal) -> str:
    if score >= GREEN_MIN:
        return "GREEN"
    if score >= YELLOW_MIN:
        return "YELLOW"
    return "RED"


def compute_health_score(
    *,
    budgets: list[BudgetInput],
    income: Decimal,
    month_spend: Decimal,
    predicted: Decimal,
    last_month: Decimal,
    anomalous: int,
    total_txns: int,
) -> HealthResult:
    for name, value in (("income", income), ("month_spend", month_spend),
                        ("predicted", predicted), ("last_month", last_month)):
        _check_money(name, value)
    _check_count("anomalous", anomalous)
    _check_count("total_txns", total_txns)
    if anomalous > total_txns:
        raise ValueError("anomalous must not exceed total_txns")
    for bud in budgets:
        _check_money(f"budget[{bud.category}].limit", bud.limit)
        _check_money(f"budget[{bud.category}].spent", bud.spent)

    with localcontext() as ctx:  # fixed precision so results never depend on the caller's context
        ctx.prec = 28

        # B: budget adherence
        total_budget = sum((bud.limit for bud in budgets), _ZERO)
        overspent = [(bud, bud.spent - bud.limit) for bud in budgets if bud.spent > bud.limit]
        total_over = sum((over for _, over in overspent), _ZERO)
        b_raw = _ONE - total_over / max(total_budget, _ONE)

        # S: savings rate against the 20% target
        if income == 0:
            savings_rate = _ZERO
            s_raw = _ZERO
        else:
            savings_rate = max(_ZERO, income - month_spend) / income
            s_raw = savings_rate / SAVINGS_TARGET

        # T: forecast trend versus last month
        if last_month == 0:
            change = _ZERO
            t_raw = _ONE
        else:
            change = (predicted - last_month) / last_month
            t_raw = _ONE - max(_ZERO, change)

        # A: share of unusual transactions this month
        a_raw = _ZERO if total_txns == 0 else Decimal(anomalous) / Decimal(total_txns)

        # The ONE place where components are clamped and rounded (4 dp) and the score rounded (2 dp),
        # so every path, special cases included, returns the same precision.
        b, s, t, a = (_q4(_clamp(x)) for x in (b_raw, s_raw, t_raw, a_raw))
        values = {"budget": b, "savings": s, "trend": t, "anomaly": _ONE - a}
        score = _q2(_HUNDRED * sum((WEIGHTS[k] * values[k] for k in _ORDER), _ZERO))

    band = band_for(score)
    points = {k: _q2(WEIGHTS[k] * values[k] * _HUNDRED) for k in _ORDER}
    lost = {k: _q2(WEIGHTS[k] * _HUNDRED) - points[k] for k in _ORDER}

    components = {
        "budget": {
            "value": str(b), "weight": str(WEIGHTS["budget"]), "weighted_points": str(points["budget"]),
            "total_budget": str(_q2(total_budget)), "total_overspend": str(_q2(total_over)),
            "overspent": [
                {"category": bud.category, "limit": str(_q2(bud.limit)), "spent": str(_q2(bud.spent)),
                 "over": str(_q2(over))}
                for bud, over in sorted(overspent, key=lambda p: (-p[1], p[0].category))
            ],
        },
        "savings": {
            "value": str(s), "weight": str(WEIGHTS["savings"]), "weighted_points": str(points["savings"]),
            "income": str(_q2(income)), "month_spend": str(_q2(month_spend)),
            "savings_rate": str(_q4(savings_rate)), "target": str(SAVINGS_TARGET),
        },
        "trend": {
            "value": str(t), "weight": str(WEIGHTS["trend"]), "weighted_points": str(points["trend"]),
            "last_month": str(_q2(last_month)), "predicted": str(_q2(predicted)),
            "change_pct": str(_q2(change * _HUNDRED)),
        },
        "anomaly": {
            "value": str(a), "weight": str(WEIGHTS["anomaly"]), "weighted_points": str(points["anomaly"]),
            "anomalous": anomalous, "total": total_txns,
        },
    }

    losers = sorted((k for k in _ORDER if lost[k] > 0), key=lambda k: (-lost[k], _ORDER.index(k)))
    messages = [_message(k, components, overspent, income, month_spend, savings_rate, change,
                         anomalous, total_txns) for k in losers][:MAX_MESSAGES]
    if not messages:
        messages = ["All four areas are on track."]

    explanation = {"components": components, "messages": messages,
                   "weakest": losers[0] if losers else None}
    return HealthResult(b=b, s=s, t=t, a=a, score=score, band=band, explanation=explanation)


def _message(key, components, overspent, income, month_spend, savings_rate, change, anomalous, total):
    if key == "budget":
        worst, over = sorted(overspent, key=lambda p: (-p[1], p[0].category))[0]
        extra = len(overspent) - 1
        tail = "" if extra == 0 else f" (and {extra} more {'category' if extra == 1 else 'categories'})"
        return f"{worst.category} is {_money(over)} over budget{tail}"
    if key == "savings":
        if income == 0:
            return "No monthly income is set, so savings can't be scored"
        if month_spend > income:
            return f"You've spent {_money(month_spend)} this month, more than your {_money(income)} income"
        if month_spend == income:
            return f"You've spent {_money(month_spend)} this month, reaching your {_money(income)} income"
        return f"You're saving {_pct(savings_rate)} of income; the target is {_pct(SAVINGS_TARGET)}"
    if key == "trend":
        return f"Spending is forecast to rise {_pct(change)} over last month"
    noun = "transaction" if anomalous == 1 else "transactions"
    return f"{anomalous} unusual {noun} out of {total} this month"
