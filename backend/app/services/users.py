from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core import clock
from app.core.errors import AppError
from app.core.security import create_access_token, hash_password, verify_password
from app.models import User, WalletProfile
from app.schemas import LoginIn, ProfileIn, ProfileOut, RegisterIn, TokenOut, UserOut


def user_out(user: User) -> UserOut:
    profile = user.profile
    return UserOut(
        user_id=user.user_id,
        full_name=user.full_name,
        email=user.email,
        role=user.role,
        is_active=user.is_active,
        profile_complete=user.role == "ADMIN" or (profile is not None and profile.next_salary_date is not None),
        created_at=user.created_at,
    )


def _token(user: User) -> TokenOut:
    token, expires_in = create_access_token(user.user_id, user.role)
    return TokenOut(access_token=token, expires_in=expires_in, user=user_out(user))


def register(db: Session, data: RegisterIn) -> TokenOut:
    exists = db.scalar(select(User.user_id).where(func.lower(User.email) == data.email))
    if exists:
        raise AppError(409, "EMAIL_TAKEN", "An account with this email already exists.", {"email": "Already registered"})
    user = User(full_name=data.full_name, email=data.email, password_hash=hash_password(data.password), role="USER")
    user.profile = WalletProfile()
    db.add(user)
    try:
        db.commit()  # user + wallet profile in one transaction
    except IntegrityError:  # two registrations racing for the same email
        db.rollback()
        raise AppError(409, "EMAIL_TAKEN", "An account with this email already exists.", {"email": "Already registered"})
    db.refresh(user)
    return _token(user)


def login(db: Session, data: LoginIn) -> TokenOut:
    user = db.scalar(select(User).where(func.lower(User.email) == data.email))
    # Same message and same bcrypt cost whether the email exists or not
    if not verify_password(data.password, user.password_hash if user else None) or user is None:
        raise AppError(401, "INVALID_CREDENTIALS", "Email or password is incorrect.")
    if not user.is_active:
        raise AppError(403, "ACCOUNT_SUSPENDED", "This account is suspended.")
    return _token(user)


def get_profile(user: User) -> ProfileOut:
    p = user.profile
    return ProfileOut(
        monthly_income=p.monthly_income,
        emergency_reserve=p.emergency_reserve,
        next_salary_date=p.next_salary_date,
        current_balance=p.current_balance,
    )


def update_profile(db: Session, user: User, data: ProfileIn) -> ProfileOut:
    if data.next_salary_date < clock.today():
        raise AppError(400, "INVALID_DATE", "Next salary date cannot be in the past.",
                       {"next_salary_date": "Must be today or later"})
    p = user.profile
    p.monthly_income = data.monthly_income
    p.emergency_reserve = data.emergency_reserve
    p.next_salary_date = data.next_salary_date
    p.updated_at = clock.now()
    db.commit()
    return get_profile(user)
