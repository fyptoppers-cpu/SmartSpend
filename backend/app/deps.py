from uuid import UUID

import jwt
from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from app.core.db import get_db
from app.core.errors import AppError
from app.core.security import decode_access_token
from app.models import User

_bearer = HTTPBearer(auto_error=False)


def get_current_user(
    creds: HTTPAuthorizationCredentials | None = Depends(_bearer),
    db: Session = Depends(get_db),
) -> User:
    if creds is None or creds.scheme.lower() != "bearer":
        raise AppError(401, "UNAUTHORIZED", "Please log in.")
    try:
        payload = decode_access_token(creds.credentials)
        user_id = UUID(payload["sub"])
    except (jwt.PyJWTError, ValueError, KeyError):
        raise AppError(401, "INVALID_TOKEN", "Your session is invalid or expired. Please log in again.")
    user = db.get(User, user_id)
    if user is None:
        raise AppError(401, "INVALID_TOKEN", "Your session is invalid or expired. Please log in again.")
    if not user.is_active:  # suspension takes effect immediately, even for issued tokens (T3.15)
        raise AppError(403, "ACCOUNT_SUSPENDED", "This account is suspended.")
    return user


def require_user(user: User = Depends(get_current_user)) -> User:
    if user.role != "USER":
        raise AppError(403, "FORBIDDEN", "This area is for wallet users.")
    return user


def require_admin(user: User = Depends(get_current_user)) -> User:
    # role is read from the database, not trusted from the token
    if user.role != "ADMIN":
        raise AppError(403, "FORBIDDEN", "Admins only.")
    return user
