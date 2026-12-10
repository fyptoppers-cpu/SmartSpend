"""Spending Health Score engine (D24, replaces the SRDS §5.6.3 four-part formula at the user's request).
Pure function: no DB, no I/O, no clock.

    HS = clamp((income − expenses) / income × 100, 0, 100)     income = 0 → HS = 0

income and expenses are this calendar month's recorded INCOME and EXPENSE totals.
HS is the share of this month's income that has not been spent.

Band: score ≥ 70 GREEN · 30 ≤ score < 70 YELLOW (shown as "Amber") · < 30 RED (on the 2-dp score).
All math is Decimal; the score and spent_pct are rounded to 2 dp (ROUND_HALF_UP) in one place.
"""
from __future__ import annotations

from dataclasses import dataclass
from decimal import ROUND_HALF_UP, Decimal, localcontext

FORMULA = "income_ratio_v1"
GREEN_MIN = Decimal("70")
YELLOW_MIN = Decimal("30")

_ZERO = Decimal("0")
_HUNDRED = Decimal("100")
_CENT = Decimal("0.01")


@dataclass(frozen=True)
class HealthResult:
    score: Decimal            # 0.00 .. 100.00
    band: str                 # GREEN | YELLOW | RED
    income: Decimal           # 2 dp
    expenses: Decimal         # 2 dp
    left: Decimal             # income − expenses, 2 dp, negative when overspent
    spent_pct: Decimal | None  # expenses / income × 100, 2 dp, may exceed 100; None when income = 0
    messages: list[str]


def _q2(x: Decimal) -> Decimal:
    return x.quantize(_CENT, rounding=ROUND_HALF_UP)


def _money(x: Decimal) -> str:
    return f"PKR {x:,.2f}"


def _pct(x: Decimal) -> str:
    """2-dp percent without trailing zeros: 81.00 → '81%', 12.50 → '12.5%'."""
    text = f"{x:.2f}".rstrip("0").rstrip(".")
    return f"{text}%"


def band_for(score: Decimal) -> str:
    if score >= GREEN_MIN:
        return "GREEN"
    if score >= YELLOW_MIN:
        return "YELLOW"
    return "RED"


def _check_money(name: str, value: Decimal) -> None:
    if not isinstance(value, Decimal) or isinstance(value, bool):
        raise TypeError(f"{name} must be Decimal, got {type(value).__name__}")
    if not value.is_finite():
        raise ValueError(f"{name} must be finite")
    if value < 0:
        raise ValueError(f"{name} must not be negative")


def compute_health_score(*, income: Decimal, expenses: Decimal) -> HealthResult:
    _check_money("income", income)
    _check_money("expenses", expenses)

    with localcontext() as ctx:  # fixed precision so results never depend on the caller's context
        ctx.prec = 28
        income2, expenses2 = _q2(income), _q2(expenses)
        left = income2 - expenses2
        if income2 == 0:
            score, spent_pct = _ZERO, None
        else:
            raw = left / income2 * _HUNDRED
            score = min(_HUNDRED, max(_ZERO, raw))
            spent_pct = _q2(expenses2 / income2 * _HUNDRED)
        score = _q2(score)  # the ONE place the score is rounded

    band = band_for(score)
    messages: list[str] = []
    if income2 == 0:
        messages.append("No income recorded this month yet. Add your income to see your score.")
        if expenses2 > 0:
            messages.append(f"You have spent {_money(expenses2)} this month.")
    else:
        if left < 0:
            messages.append(f"You have spent {_money(-left)} more than your income this month.")
        elif left == 0:
            messages.append("You have spent all of this month's income.")
        else:
            messages.append(f"You have {_money(left)} ({_pct(score)}) of this month's income left.")
        if band != "GREEN":
            keep = _q2(income2 * GREEN_MIN / _HUNDRED)
            max_spend = income2 - keep
            messages.append(f"Green means keeping at least 70% of your income: "
                            f"spending at most {_money(max_spend)} of {_money(income2)}.")
    return HealthResult(score=score, band=band, income=income2, expenses=expenses2, left=left,
                        spent_pct=spent_pct, messages=messages)
