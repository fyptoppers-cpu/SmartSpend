"""Health Score service (FR-22): gathers the engine inputs per D20, logs every computation.

D20 (PLAN.md §3): income = profile monthly_income; monthSpend / lastMonth = EXPENSE totals of the
current / previous calendar month (Asia/Karachi, app.core.clock); spent per budget category comes
from this month's EXPENSE transactions; predicted = 3-month moving average (stand-in until the
Step 5.3 forecaster); A = anomalous / all EXPENSE transactions this month.
"""
from datetime import date, timedelta
from decimal import ROUND_HALF_UP, Decimal

from sqlalchemy import Date, and_, case, cast, func, select
from sqlalchemy.orm import Session

from app.core import clock
from app.engines.health_score import BudgetInput, band_for, compute_health_score
from app.models import Budget, Category, HealthScoreLog, Transaction, User, WalletProfile
from app.schemas import HealthScoreHistoryItem, HealthScoreOut

PREDICTOR_NAME = "moving_average_3m"
PREDICTOR_MONTHS = 3
_ZERO = Decimal("0")


def _month_start(d: date) -> date:
    return d.replace(day=1)


def _next_month(start: date) -> date:
    return (start + timedelta(days=32)).replace(day=1)


def _prev_month(start: date) -> date:
    return (start - timedelta(days=1)).replace(day=1)



def predict_month_spend(db: Session, user: User, today: date) -> Decimal:
    """D20(e) stand-in forecast: mean EXPENSE total of the last 3 completed calendar months,
    ignoring months before the user's first transaction. No completed month → last month's total
    (so T = 1). Step 5.3 replaces this with the forecasting adapter."""
    current = _month_start(today)
    oldest = current
    for _ in range(PREDICTOR_MONTHS):
        oldest = _prev_month(oldest)

    # one round trip: per-month totals plus the user's first transaction date (any type)
    first_tx_sq = (select(func.min(Transaction.tx_date))
                   .where(Transaction.user_id == user.user_id, Transaction.deleted_at.is_(None))
                   .scalar_subquery())
    month_col = cast(func.date_trunc("month", Transaction.tx_date), Date)
    rows = db.execute(
        select(month_col, func.sum(Transaction.amount), first_tx_sq)
        .where(Transaction.user_id == user.user_id, Transaction.deleted_at.is_(None),
               Transaction.tx_type == "EXPENSE",
               Transaction.tx_date >= oldest, Transaction.tx_date < current)
        .group_by(month_col)
    ).all()
    if not rows:  # no expenses in the 3 completed months: the mean and last month are both 0
        return _ZERO
    totals = {m: Decimal(v) for m, v, _ in rows}
    first_tx = rows[0][2]

    months: list[date] = []
    m = current
    for _ in range(PREDICTOR_MONTHS):
        m = _prev_month(m)
        if first_tx is not None and m >= _month_start(first_tx):
            months.append(m)
    if not months:
        return totals.get(_prev_month(current), _ZERO)
    mean = sum((totals.get(x, _ZERO) for x in months), _ZERO) / Decimal(len(months))
    return mean.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)


def get_health_score(db: Session, user: User) -> HealthScoreOut:
    today = clock.today()
    start = _month_start(today)
    end = _next_month(start)
    prev = _prev_month(start)

    # 1 round trip: EXPENSE sums / counts / anomalies per (month, category) for last + this month
    month_col = cast(func.date_trunc("month", Transaction.tx_date), Date)
    tx_rows = db.execute(
        select(
            month_col,
            Transaction.category_id,
            func.sum(Transaction.amount),
            func.count(),
            func.sum(case((Transaction.is_anomaly, 1), else_=0)),
        )
        .where(Transaction.user_id == user.user_id, Transaction.deleted_at.is_(None),
               Transaction.tx_type == "EXPENSE",
               Transaction.tx_date >= prev, Transaction.tx_date < end)
        .group_by(month_col, Transaction.category_id)
    ).all()
    this_month = [r for r in tx_rows if r[0] == start]
    spent_by_cat = {cid: Decimal(total) for _, cid, total, _, _ in this_month}
    month_spend = sum(spent_by_cat.values(), _ZERO)
    total_txns = sum(int(n) for _, _, _, n, _ in this_month)
    anomalous = sum(int(a or 0) for _, _, _, _, a in this_month)
    last_month = sum((Decimal(total) for m, _, total, _, _ in tx_rows if m == prev), _ZERO)

    # 1 round trip: profile income + this month's budget rows (every user has a profile row)
    prof_rows = db.execute(
        select(WalletProfile.monthly_income, Category.name, Budget.category_id, Budget.limit_amount)
        .select_from(WalletProfile)
        .outerjoin(Budget, and_(Budget.user_id == WalletProfile.user_id, Budget.month == start))
        .outerjoin(Category, Category.category_id == Budget.category_id)
        .where(WalletProfile.user_id == user.user_id)
        .order_by(Category.name)
    ).all()
    income = Decimal(prof_rows[0][0]) if prof_rows else _ZERO
    budgets = [BudgetInput(category=name, limit=Decimal(limit), spent=spent_by_cat.get(cid, _ZERO))
               for _, name, cid, limit in prof_rows if cid is not None]

    predicted = predict_month_spend(db, user, today)

    result = compute_health_score(
        budgets=budgets, income=income, month_spend=month_spend, predicted=predicted,
        last_month=last_month, anomalous=anomalous, total_txns=total_txns,
    )
    explanation = {**result.explanation, "month": start.isoformat(), "predictor": PREDICTOR_NAME}

    log = HealthScoreLog(
        user_id=user.user_id, score_value=result.score, b_score=result.b, s_score=result.s,
        t_score=result.t, a_score=result.a, explanation=explanation, computed_at=clock.now(),
    )
    db.add(log)
    db.commit()  # reads above + this insert = one transaction

    return HealthScoreOut(score=result.score, band=result.band, b=result.b, s=result.s, t=result.t,
                          a=result.a, explanation=explanation, computed_at=log.computed_at)


def list_history(db: Session, user: User, limit: int) -> list[HealthScoreHistoryItem]:
    rows = db.execute(
        select(HealthScoreLog.hs_id, HealthScoreLog.score_value, HealthScoreLog.b_score,
               HealthScoreLog.s_score, HealthScoreLog.t_score, HealthScoreLog.a_score,
               HealthScoreLog.computed_at)
        .where(HealthScoreLog.user_id == user.user_id)
        .order_by(HealthScoreLog.computed_at.desc(), HealthScoreLog.hs_id.desc())
        .limit(limit)
    ).all()
    return [HealthScoreHistoryItem(hs_id=r.hs_id, score=r.score_value, band=band_for(r.score_value),
                                   b=r.b_score, s=r.s_score, t=r.t_score, a=r.a_score,
                                   computed_at=r.computed_at) for r in rows]
