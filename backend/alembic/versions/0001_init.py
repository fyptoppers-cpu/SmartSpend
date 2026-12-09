"""Initial SmartSpend schema (PLAN.md §4: ERD + class diagram + FR support tables).

Revision ID: 0001_init
"""
from alembic import op

revision = "0001_init"
down_revision = None
branch_labels = None
depends_on = None

TABLES = [
    "users", "wallet_profiles", "categories", "transactions", "budgets", "bills",
    "health_score_logs", "rescue_plans", "rescue_plan_items", "category_overrides",
    "admin_audit_logs", "ai_service_config",
]

UPGRADE_SQL = """
CREATE TABLE users (
    user_id        uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    full_name      varchar(100) NOT NULL CHECK (char_length(btrim(full_name)) >= 2),
    email          varchar(254) NOT NULL CHECK (email = lower(btrim(email))),
    password_hash  varchar(255) NOT NULL,
    role           varchar(10)  NOT NULL DEFAULT 'USER' CHECK (role IN ('USER','ADMIN')),
    is_active      boolean      NOT NULL DEFAULT true,
    created_at     timestamptz  NOT NULL DEFAULT now(),
    updated_at     timestamptz  NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX uq_users_email_lower ON users (lower(email));

CREATE TABLE wallet_profiles (
    profile_id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id            uuid NOT NULL UNIQUE REFERENCES users(user_id) ON DELETE CASCADE,
    current_balance    numeric(14,2) NOT NULL DEFAULT 0 CHECK (current_balance >= 0),
    monthly_income     numeric(14,2) NOT NULL DEFAULT 0 CHECK (monthly_income >= 0),
    next_salary_date   date,
    emergency_reserve  numeric(14,2) NOT NULL DEFAULT 0 CHECK (emergency_reserve >= 0),
    updated_at         timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE categories (
    category_id   smallint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name          varchar(40) NOT NULL UNIQUE,
    default_tier  varchar(10) NOT NULL CHECK (default_tier IN ('PROTECTED','FLEXIBLE')),
    is_active     boolean NOT NULL DEFAULT true,
    is_ml_class   boolean NOT NULL DEFAULT true
);

CREATE TABLE transactions (
    transaction_id      uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id             uuid NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    tx_type             varchar(7) NOT NULL CHECK (tx_type IN ('INCOME','EXPENSE')),
    merchant            varchar(100) NOT NULL CHECK (char_length(btrim(merchant)) >= 1),
    amount              numeric(14,2) NOT NULL CHECK (amount > 0),
    category_id         smallint REFERENCES categories(category_id),
    category_source     varchar(12) CHECK (category_source IN ('USER','AI','AI_FALLBACK')),
    is_manual_override  boolean NOT NULL DEFAULT false,
    ai_confidence       numeric(5,4) CHECK (ai_confidence BETWEEN 0 AND 1),
    is_anomaly          boolean NOT NULL DEFAULT false,
    anomaly_score       double precision,
    tx_date             date NOT NULL,
    client_ref          uuid NOT NULL,
    created_at          timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT uq_tx_user_client_ref UNIQUE (user_id, client_ref),
    CONSTRAINT ck_tx_category CHECK (
        (tx_type = 'INCOME'  AND category_id IS NULL AND category_source IS NULL) OR
        (tx_type = 'EXPENSE' AND category_id IS NOT NULL AND category_source IS NOT NULL))
);
CREATE INDEX ix_tx_user_date ON transactions (user_id, tx_date DESC, created_at DESC);
CREATE INDEX ix_tx_user_category ON transactions (user_id, category_id);

CREATE TABLE budgets (
    budget_id     uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id       uuid NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    category_id   smallint NOT NULL REFERENCES categories(category_id),
    month         date NOT NULL CHECK (extract(day FROM month) = 1),
    tier          varchar(10) NOT NULL CHECK (tier IN ('PROTECTED','FLEXIBLE')),
    limit_amount  numeric(14,2) NOT NULL CHECK (limit_amount >= 0),
    spent_amount  numeric(14,2) NOT NULL DEFAULT 0 CHECK (spent_amount >= 0),
    CONSTRAINT uq_budget UNIQUE (user_id, category_id, month)
);

CREATE TABLE bills (
    bill_id     uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id     uuid NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    title       varchar(100) NOT NULL CHECK (char_length(btrim(title)) >= 1),
    amount      numeric(14,2) NOT NULL CHECK (amount > 0),
    due_date    date NOT NULL,
    recurrence  varchar(7) NOT NULL DEFAULT 'NONE' CHECK (recurrence IN ('NONE','MONTHLY')),
    is_paid     boolean NOT NULL DEFAULT false,
    paid_at     timestamptz
);

CREATE TABLE health_score_logs (
    hs_id        uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id      uuid NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    score_value  numeric(5,2) NOT NULL CHECK (score_value BETWEEN 0 AND 100),
    b_score      numeric(5,4) NOT NULL CHECK (b_score BETWEEN 0 AND 1),
    s_score      numeric(5,4) NOT NULL CHECK (s_score BETWEEN 0 AND 1),
    t_score      numeric(5,4) NOT NULL CHECK (t_score BETWEEN 0 AND 1),
    a_score      numeric(5,4) NOT NULL CHECK (a_score BETWEEN 0 AND 1),
    explanation  jsonb,
    computed_at  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE rescue_plans (
    plan_id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id               uuid NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    purchase_merchant     varchar(100) NOT NULL,
    proposed_amount       numeric(14,2) NOT NULL CHECK (proposed_amount > 0),
    purchase_category_id  smallint REFERENCES categories(category_id),
    shortfall             numeric(14,2) NOT NULL CHECK (shortfall > 0),
    status                varchar(10) NOT NULL DEFAULT 'PROPOSED' CHECK (status IN ('PROPOSED','ACCEPTED','DECLINED')),
    created_at            timestamptz NOT NULL DEFAULT now(),
    resolved_at           timestamptz
);

CREATE TABLE rescue_plan_items (
    item_id      uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    plan_id      uuid NOT NULL REFERENCES rescue_plans(plan_id) ON DELETE CASCADE,
    category_id  smallint NOT NULL REFERENCES categories(category_id),
    cut_amount   numeric(14,2) NOT NULL CHECK (cut_amount > 0)
);

CREATE TABLE category_overrides (
    override_id      uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    transaction_id   uuid NOT NULL REFERENCES transactions(transaction_id) ON DELETE CASCADE,
    user_id          uuid NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    old_category_id  smallint REFERENCES categories(category_id),
    new_category_id  smallint NOT NULL REFERENCES categories(category_id),
    model_name       varchar(60),
    ai_confidence    numeric(5,4),
    created_at       timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE admin_audit_logs (
    audit_id        uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    admin_id        uuid NOT NULL REFERENCES users(user_id),
    action          varchar(60) NOT NULL,
    target_user_id  uuid REFERENCES users(user_id) ON DELETE SET NULL,
    details         jsonb,
    created_at      timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE ai_service_config (
    service_name    varchar(30) PRIMARY KEY CHECK (service_name IN ('categorization','anomaly','forecasting','assistant')),
    active_adapter  varchar(40) NOT NULL,
    updated_by      uuid REFERENCES users(user_id) ON DELETE SET NULL,
    updated_at      timestamptz NOT NULL DEFAULT now()
);

INSERT INTO categories (name, default_tier, is_ml_class) VALUES
    ('Food', 'FLEXIBLE', true),
    ('Transport', 'FLEXIBLE', true),
    ('Shopping', 'FLEXIBLE', true),
    ('Bills', 'PROTECTED', true),
    ('Education', 'PROTECTED', true),
    ('Other', 'FLEXIBLE', false);

INSERT INTO ai_service_config (service_name, active_adapter) VALUES
    ('categorization', 'tfidf_lr'),
    ('anomaly', 'zscore'),
    ('forecasting', 'moving_average'),
    ('assistant', 'intent_rules');
"""


def upgrade() -> None:
    for statement in UPGRADE_SQL.split(";\n"):
        if statement.strip():
            op.execute(statement)
    # Supabase exposes tables through its auto REST API; RLS with no policies blocks that.
    # The backend connects as the table owner, which RLS does not restrict.
    for table in TABLES:
        op.execute(f"ALTER TABLE {table} ENABLE ROW LEVEL SECURITY")


def downgrade() -> None:
    for table in reversed(TABLES):
        op.execute(f"DROP TABLE IF EXISTS {table} CASCADE")
