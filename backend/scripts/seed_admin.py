"""Create (or re-activate) the admin account from .env.
Run from the backend folder:  python -m scripts.seed_admin"""
from sqlalchemy import func, select

from app.core.config import settings
from app.core.db import SessionLocal
from app.core.security import hash_password
from app.models import User
from app.schemas import check_password_strength


def main() -> None:
    if not settings.admin_seed_email or not settings.admin_seed_password:
        raise SystemExit("Set ADMIN_SEED_EMAIL and ADMIN_SEED_PASSWORD in .env first.")
    check_password_strength(settings.admin_seed_password)
    email = settings.admin_seed_email.strip().lower()
    with SessionLocal() as db:
        user = db.scalar(select(User).where(func.lower(User.email) == email))
        if user is None:
            db.add(User(full_name=settings.admin_seed_name, email=email,
                        password_hash=hash_password(settings.admin_seed_password), role="ADMIN"))
            print(f"Admin created: {email}")
        else:
            user.role, user.is_active = "ADMIN", True
            user.password_hash = hash_password(settings.admin_seed_password)
            print(f"Admin updated: {email}")
        db.commit()


if __name__ == "__main__":
    main()
