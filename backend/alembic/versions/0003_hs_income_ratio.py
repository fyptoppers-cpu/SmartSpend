"""Health Score D24: the score is now income vs expenses, so the old component columns
(b_score, s_score, t_score, a_score) are no longer filled. Kept (nullable) so older log rows survive.

No new table, so no new RLS statement is needed.
"""
from alembic import op

revision = "0003_hs_income_ratio"
down_revision = "0002_tx_soft_delete"
branch_labels = None
depends_on = None

_COLUMNS = ("b_score", "s_score", "t_score", "a_score")


def upgrade() -> None:
    for col in _COLUMNS:
        op.execute(f"ALTER TABLE health_score_logs ALTER COLUMN {col} DROP NOT NULL")


def downgrade() -> None:
    # rows written under D24 have NULL components; they cannot satisfy NOT NULL again
    op.execute("DELETE FROM health_score_logs WHERE b_score IS NULL")
    for col in _COLUMNS:
        op.execute(f"ALTER TABLE health_score_logs ALTER COLUMN {col} SET NOT NULL")
