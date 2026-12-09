from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.core.db import get_db
from app.deps import get_current_user, require_user
from app.models import User
from app.schemas import LoginIn, ProfileIn, ProfileOut, RegisterIn, TokenOut, UserOut
from app.services import users

router = APIRouter(tags=["auth & profile"])


@router.post("/auth/register", response_model=TokenOut, status_code=201)
def register(data: RegisterIn, db: Session = Depends(get_db)):
    return users.register(db, data)


@router.post("/auth/login", response_model=TokenOut)
def login(data: LoginIn, db: Session = Depends(get_db)):
    return users.login(db, data)


@router.get("/auth/me", response_model=UserOut)
def me(user: User = Depends(get_current_user)):
    return users.user_out(user)


@router.get("/profile", response_model=ProfileOut)
def get_profile(user: User = Depends(require_user)):
    return users.get_profile(user)


@router.put("/profile", response_model=ProfileOut)
def put_profile(data: ProfileIn, user: User = Depends(require_user), db: Session = Depends(get_db)):
    return users.update_profile(db, user, data)
