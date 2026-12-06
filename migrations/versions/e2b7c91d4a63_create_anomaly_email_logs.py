
"""Create anomaly email logs table.

Revision ID: e2b7c91d4a63
Revises: d7a91c42e610
Create Date: 2026-12-06
"""

from alembic import op
import sqlalchemy as sa


revision = "e2b7c91d4a63"
down_revision = "d7a91c42e610"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "anomaly_email_logs",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("anomaly_id", sa.Integer(), nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=True),
        sa.Column("recipients", sa.JSON(), nullable=False),
        sa.Column("status", sa.String(length=20), nullable=False),
        sa.Column(
            "attempted_at",
            sa.DateTime(timezone=True),
            nullable=False,
        ),
        sa.Column(
            "sent_at",
            sa.DateTime(timezone=True),
            nullable=True,
        ),
        sa.Column("error_message", sa.Text(), nullable=True),

        sa.ForeignKeyConstraint(
            ["anomaly_id"],
            ["anomalies.id"],
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            ondelete="SET NULL",
        ),
        sa.PrimaryKeyConstraint("id"),
    )

    op.create_index(
        "ix_anomaly_email_logs_anomaly_id",
        "anomaly_email_logs",
        ["anomaly_id"],
        unique=False,
    )

    op.create_index(
        "ix_anomaly_email_logs_status",
        "anomaly_email_logs",
        ["status"],
        unique=False,
    )


def downgrade():
    op.drop_index(
        "ix_anomaly_email_logs_status",
        table_name="anomaly_email_logs",
    )

    op.drop_index(
        "ix_anomaly_email_logs_anomaly_id",
        table_name="anomaly_email_logs",
    )

    op.drop_table("anomaly_email_logs")
