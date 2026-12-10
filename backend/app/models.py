"""ORM classes mirroring alembic/versions/ (the migrations are the source of truth
for constraints; these classes are for querying)."""
import uuid
from datetime import date, datetime
from decimal import Decimal

from sqlalchemy import Boolean, Date, DateTime, ForeignKey, Numeric, SmallInteger, String, text
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column, relationship


class Base(DeclarativeBase):
    pass


def _uuid_pk() -> Mapped[uuid.UUID]:
    return mapped_column(UUID(as_uuid=True), primary_key=True, server_default=text("gen_random_uuid()"))


def _created() -> Mapped[datetime]:
    return mapped_column(DateTime(timezone=True), server_default=text("now()"))


class User(Base):
    __tablename__ = "users"
    user_id: Mapped[uuid.UUID] = _uuid_pk()
    full_name: Mapped[str] = mapped_column(String(100))
    email: Mapped[str] = mapped_column(String(254))
    password_hash: Mapped[str] = mapped_column(String(255))
    role: Mapped[str] = mapped_column(String(10), default="USER")
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = _created()
    updated_at: Mapped[datetime] = _created()

    profile: Mapped["WalletProfile"] = relationship(back_populates="user", uselist=False)


class WalletProfile(Base):
    __tablename__ = "wallet_profiles"
    profile_id: Mapped[uuid.UUID] = _uuid_pk()
    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.user_id", ondelete="CASCADE"), unique=True)
    current_balance: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"))
    monthly_income: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"))
    next_salary_date: Mapped[date | None] = mapped_column(Date, nullable=True)
    emergency_reserve: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"))
    updated_at: Mapped[datetime] = _created()

    user: Mapped[User] = relationship(back_populates="profile")


class Category(Base):
    __tablename__ = "categories"
    category_id: Mapped[int] = mapped_column(SmallInteger, primary_key=True)
    name: Mapped[str] = mapped_column(String(40), unique=True)
    default_tier: Mapped[str] = mapped_column(String(10))
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    is_ml_class: Mapped[bool] = mapped_column(Boolean, default=True)


class Transaction(Base):
    __tablename__ = "transactions"
    transaction_id: Mapped[uuid.UUID] = _uuid_pk()
    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.user_id", ondelete="CASCADE"))
    tx_type: Mapped[str] = mapped_column(String(7))
    merchant: Mapped[str] = mapped_column(String(100))
    amount: Mapped[Decimal] = mapped_column(Numeric(14, 2))
    category_id: Mapped[int | None] = mapped_column(ForeignKey("categories.category_id"), nullable=True)
    category_source: Mapped[str | None] = mapped_column(String(12), nullable=True)
    is_manual_override: Mapped[bool] = mapped_column(Boolean, default=False)
    ai_confidence: Mapped[Decimal | None] = mapped_column(Numeric(5, 4), nullable=True)
    is_anomaly: Mapped[bool] = mapped_column(Boolean, default=False)
    anomaly_score: Mapped[float | None] = mapped_column(nullable=True)
    tx_date: Mapped[date] = mapped_column(Date)
    client_ref: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True))
    created_at: Mapped[datetime] = _created()
    deleted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)  # 0002

    category: Mapped[Category | None] = relationship(lazy="joined")


class CategoryOverride(Base):
    __tablename__ = "category_overrides"
    override_id: Mapped[uuid.UUID] = _uuid_pk()
    transaction_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("transactions.transaction_id", ondelete="CASCADE"))
    user_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True))
    old_category_id: Mapped[int | None] = mapped_column(SmallInteger, nullable=True)
    new_category_id: Mapped[int] = mapped_column(SmallInteger)
    model_name: Mapped[str | None] = mapped_column(String(60), nullable=True)
    ai_confidence: Mapped[Decimal | None] = mapped_column(Numeric(5, 4), nullable=True)
    created_at: Mapped[datetime] = _created()


class AdminAuditLog(Base):
    __tablename__ = "admin_audit_logs"
    audit_id: Mapped[uuid.UUID] = _uuid_pk()
    admin_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True))
    action: Mapped[str] = mapped_column(String(60))
    target_user_id: Mapped[uuid.UUID | None] = mapped_column(UUID(as_uuid=True), nullable=True)
    details: Mapped[dict | None] = mapped_column(JSONB, nullable=True)
    created_at: Mapped[datetime] = _created()


class Budget(Base):
    __tablename__ = "budgets"
    budget_id: Mapped[uuid.UUID] = _uuid_pk()
    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.user_id", ondelete="CASCADE"))
    category_id: Mapped[int] = mapped_column(SmallInteger, ForeignKey("categories.category_id"))
    month: Mapped[date] = mapped_column(Date)  # always the 1st of the month (CHECK in 0001_init)
    tier: Mapped[str] = mapped_column(String(10))
    limit_amount: Mapped[Decimal] = mapped_column(Numeric(14, 2))
    spent_amount: Mapped[Decimal] = mapped_column(Numeric(14, 2), default=Decimal("0"))


class Bill(Base):
    __tablename__ = "bills"
    bill_id: Mapped[uuid.UUID] = _uuid_pk()
    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.user_id", ondelete="CASCADE"))
    title: Mapped[str] = mapped_column(String(100))
    amount: Mapped[Decimal] = mapped_column(Numeric(14, 2))
    due_date: Mapped[date] = mapped_column(Date)
    recurrence: Mapped[str] = mapped_column(String(7), default="NONE")
    is_paid: Mapped[bool] = mapped_column(Boolean, default=False)
    paid_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)


class HealthScoreLog(Base):
    __tablename__ = "health_score_logs"
    hs_id: Mapped[uuid.UUID] = _uuid_pk()
    user_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.user_id", ondelete="CASCADE"))
    score_value: Mapped[Decimal] = mapped_column(Numeric(5, 2))
    b_score: Mapped[Decimal | None] = mapped_column(Numeric(5, 4), nullable=True)  # unused since D24
    s_score: Mapped[Decimal | None] = mapped_column(Numeric(5, 4), nullable=True)  # unused since D24
    t_score: Mapped[Decimal | None] = mapped_column(Numeric(5, 4), nullable=True)  # unused since D24
    a_score: Mapped[Decimal | None] = mapped_column(Numeric(5, 4), nullable=True)  # unused since D24
    explanation: Mapped[dict | None] = mapped_column(JSONB, nullable=True)
    computed_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=text("now()"))
