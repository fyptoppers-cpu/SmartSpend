"""Health Score service (D24): this month's recorded income vs expenses; logs every computation.

"This month" = calendar month of clock.today() (Asia/Karachi). Soft-deleted transactions (D23)
are excluded.
"""
from datetime import date, timedelta
from decimal import Decimal

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core import clock
from app.engines.health_score import FORMULA, band_for, compute_health_score
from app.models import HealthScoreLog, Transaction, User
from app.schemas import HealthScoreHistoryItem, HealthScoreOut

_ZERO = Decimal("0")


def _month_start(d: date) -> date:
    return d.replace(day=1)


def _next_month(start: date) -> date:
    return (start + timedelta(days=32)).replace(day=1)


def get_health_score(db: Session, user: User) -> HealthScoreOut:
    start = _month_start(clock.today())
    end = _next_month(start)

    # 1 round trip: this month's INCOME and EXPENSE totals
    totals = dict(db.execute(
        select(Transaction.tx_type, func.sum(Transaction.amount))
        .where(Transaction.user_id == user.user_id, Transaction.deleted_at.is_(None),
               Transaction.tx_date >= start, Transaction.tx_date < end)
        .group_by(Transaction.tx_type)
    ).all())
    result = compute_health_score(income=Decimal(totals.get("INCOME") or _ZERO),
                                  expenses=Decimal(totals.get("EXPENSE") or _ZERO))

    explanation = {
        "formula": FORMULA,
        "month": start.isoformat(),
        "income": str(result.income),
        "expenses": str(result.expenses),
        "left": str(result.left),
        "spent_pct": None if result.spent_pct is None else str(result.spent_pct),
        "messages": result.messages,
    }
    log = HealthScoreLog(user_id=user.user_id, score_value=result.score, explanation=explanation,
                         computed_at=clock.now())
    db.add(log)
    db.commit()  # read above + this insert = one transaction

    return HealthScoreOut(score=result.score, band=result.band, month=start, month_income=result.income,
                          month_expense=result.expenses, left=result.left, spent_pct=result.spent_pct,
                          messages=result.messages, computed_at=log.computed_at)


def list_history(db: Session, user: User, limit: int) -> list[HealthScoreHistoryItem]:
    rows = db.execute(
        select(HealthScoreLog.hs_id, HealthScoreLog.score_value, HealthScoreLog.computed_at)
        .where(HealthScoreLog.user_id == user.user_id)
        .order_by(HealthScoreLog.computed_at.desc(), HealthScoreLog.hs_id.desc())
        .limit(limit)
    ).all()
    return [HealthScoreHistoryItem(hs_id=r.hs_id, score=r.score_value, band=band_for(r.score_value),
                                   computed_at=r.computed_at) for r in rows]
