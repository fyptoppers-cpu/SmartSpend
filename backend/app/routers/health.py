"""Health Score endpoints (FR-22). HTTP only; logic lives in app.services.health."""
from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.core.db import get_db
from app.deps import require_user
from app.models import User
from app.schemas import HealthScoreHistoryItem, HealthScoreOut
from app.services import health

router = APIRouter(tags=["health-score"])


@router.get("/health-score", response_model=HealthScoreOut)
def health_score(user: User = Depends(require_user), db: Session = Depends(get_db)):
    return health.get_health_score(db, user)


@router.get("/health-score/history", response_model=list[HealthScoreHistoryItem])
def health_score_history(
    limit: int = Query(30, ge=1, le=100),
    user: User = Depends(require_user),
    db: Session = Depends(get_db),
):
    return health.list_history(db, user, limit)
