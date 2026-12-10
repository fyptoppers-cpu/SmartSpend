"""Soft delete for transactions (Step 2.3): deleted rows are kept for audit, hidden everywhere else.

No new table, so no new RLS statement is needed (transactions already has RLS enabled in 0001).
"""
from alembic import op

revision = "0002_tx_soft_delete"
down_revision = "0001_init"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.execute("ALTER TABLE transactions ADD COLUMN deleted_at timestamptz")


def downgrade() -> None:
    op.execute("ALTER TABLE transactions DROP COLUMN deleted_at")
