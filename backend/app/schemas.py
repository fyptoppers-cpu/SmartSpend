"""Request/response models. Every request model forbids unknown fields."""
import re
import unicodedata
from datetime import date, datetime
from decimal import Decimal
from typing import Annotated, Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator

Money = Annotated[Decimal, Field(max_digits=14, decimal_places=2)]
PositiveMoney = Annotated[Decimal, Field(gt=0, max_digits=14, decimal_places=2)]
NonNegMoney = Annotated[Decimal, Field(ge=0, max_digits=14, decimal_places=2)]


class In(BaseModel):
    model_config = ConfigDict(extra="forbid")


def clean_text(value: str, field: str, min_len: int, max_len: int) -> str:
    if not isinstance(value, str):
        raise ValueError(f"{field} must be text")
    value = value.strip()
    if any(unicodedata.category(ch) == "Cc" for ch in value):
        raise ValueError(f"{field} contains control characters")
    if len(value) < min_len:
        raise ValueError(f"{field} must be at least {min_len} characters")
    if len(value) > max_len:
        raise ValueError(f"{field} must be at most {max_len} characters")
    return value


def check_password_strength(value: str) -> str:
    size = len(value.encode("utf-8"))
    if size < 8:
        raise ValueError("Password must be at least 8 characters")
    if size > 72:
        raise ValueError("Password is too long (max 72 bytes)")
    if not re.search(r"[^\W\d_]", value):
        raise ValueError("Password must contain a letter")
    if not re.search(r"\d", value):
        raise ValueError("Password must contain a digit")
    return value


# ---------- auth ----------
class RegisterIn(In):
    full_name: str
    email: EmailStr
    password: str

    @field_validator("full_name", mode="before")
    @classmethod
    def _name(cls, v):
        name = clean_text(v, "Full name", 2, 100)
        # D25: no digits in any script (0-9, Urdu ۰-۹, Arabic ٠-٩); symbols are still allowed
        if any(unicodedata.category(ch) == "Nd" for ch in name):
            raise ValueError("Full name cannot contain numbers")
        return name

    @field_validator("email", mode="before")
    @classmethod
    def _email_strip(cls, v):
        return v.strip() if isinstance(v, str) else v

    @field_validator("email")
    @classmethod
    def _email_lower(cls, v: str) -> str:
        if len(v) > 254:
            raise ValueError("Email is too long")
        return v.lower()

    @field_validator("password")
    @classmethod
    def _password(cls, v: str) -> str:
        return check_password_strength(v)


class LoginIn(In):
    email: str = Field(max_length=254)
    password: str = Field(max_length=200)

    @field_validator("email")
    @classmethod
    def _email(cls, v: str) -> str:
        return v.strip().lower()


class UserOut(BaseModel):
    user_id: UUID
    full_name: str
    email: str
    role: str
    is_active: bool
    profile_complete: bool
    created_at: datetime


class TokenOut(BaseModel):
    access_token: str
    token_type: Literal["bearer"] = "bearer"
    expires_in: int
    user: UserOut


# ---------- profile ----------
class ProfileIn(In):
    monthly_income: NonNegMoney
    emergency_reserve: NonNegMoney
    next_salary_date: date


class ProfileOut(BaseModel):
    monthly_income: Decimal
    emergency_reserve: Decimal
    next_salary_date: date | None
    current_balance: Decimal


# ---------- categories ----------
class CategoryOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    category_id: int
    name: str
    default_tier: str
    is_ml_class: bool


# ---------- transactions ----------
class _TxBase(In):
    merchant: str
    amount: PositiveMoney
    tx_date: date
    client_ref: UUID

    @field_validator("merchant", mode="before")
    @classmethod
    def _merchant(cls, v):
        return clean_text(v, "Merchant", 1, 100)


class IncomeIn(_TxBase):
    pass


class ExpenseIn(_TxBase):
    category_id: int | None = None  # None → AI categorization (FR-19)


class CategoryPatchIn(In):
    category_id: int


class TxCategory(BaseModel):
    category_id: int
    name: str


class TxOut(BaseModel):
    transaction_id: UUID
    tx_type: str
    merchant: str
    amount: Decimal
    tx_date: date
    category: TxCategory | None
    category_source: str | None
    ai_confidence: float | None
    is_manual_override: bool
    needs_confirmation: bool
    is_anomaly: bool
    created_at: datetime


class TxDeleteOut(BaseModel):
    transaction_id: UUID
    tx_type: str
    amount: Decimal
    deleted_at: datetime
    current_balance: Decimal


class TxPage(BaseModel):
    items: list[TxOut]
    total: int
    page: int
    page_size: int


class WalletSummaryOut(BaseModel):
    current_balance: Decimal
    monthly_income: Decimal
    emergency_reserve: Decimal
    next_salary_date: date | None
    days_to_salary: int | None
    month_income: Decimal
    month_expense: Decimal
    safe_to_spend: Decimal | None = None  # computed in Module 7 (FR-23)


class CategorizeIn(In):
    merchant: str

    @field_validator("merchant", mode="before")
    @classmethod
    def _merchant(cls, v):
        return clean_text(v, "Merchant", 1, 100)


class CategorizeOut(BaseModel):
    category: TxCategory
    confidence: float
    model_name: str
    is_fallback: bool


class AdminUserOut(BaseModel):
    user_id: UUID
    full_name: str
    email: str
    role: str
    is_active: bool
    created_at: datetime


# ---------- health score (FR-22) ----------
class HealthScoreOut(BaseModel):
    """D24: score = share of this month's income not yet spent (0-100)."""
    score: Decimal
    band: Literal["GREEN", "YELLOW", "RED"]  # YELLOW is shown as "Amber"
    month: date
    month_income: Decimal
    month_expense: Decimal
    left: Decimal                 # month_income - month_expense; negative when overspent
    spent_pct: Decimal | None     # month_expense / month_income x 100; None when there is no income
    messages: list[str]
    computed_at: datetime


class HealthScoreHistoryItem(BaseModel):
    hs_id: UUID
    score: Decimal
    band: Literal["GREEN", "YELLOW", "RED"]
    computed_at: datetime
