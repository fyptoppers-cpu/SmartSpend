from fastapi import APIRouter, Depends, Query
from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session

from app.ai.categorization import get_categorizer
from app.core.db import get_db
from app.deps import require_admin
from app.models import User
from app.schemas import AdminUserOut

router = APIRouter(prefix="/admin", tags=["admin"])


@router.get("/users", response_model=list[AdminUserOut])
def list_users(q: str | None = Query(None, max_length=100), _: User = Depends(require_admin),
               db: Session = Depends(get_db)):
    stmt = select(User).order_by(User.created_at.desc()).limit(200)
    if q and q.strip():
        pattern = "%" + q.strip().replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") + "%"
        stmt = stmt.where(or_(User.email.ilike(pattern, escape="\\"), User.full_name.ilike(pattern, escape="\\")))
    return db.scalars(stmt).all()


@router.get("/ai/health")
def ai_health(_: User = Depends(require_admin)):
    return {"categorization": get_categorizer().health()}


@router.get("/stats")
def stats(_: User = Depends(require_admin), db: Session = Depends(get_db)):
    total = db.scalar(select(func.count()).select_from(User).where(User.role == "USER"))
    active = db.scalar(select(func.count()).select_from(User).where(User.role == "USER", User.is_active))
    return {"users_total": total, "users_active": active}
