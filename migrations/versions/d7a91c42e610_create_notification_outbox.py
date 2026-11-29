"""Create notification outbox table.

Revision ID: d7a91c42e610
Revises: c0c0928f17ee
Create Date: 2026-11-28
"""

from alembic import op
import sqlalchemy as sa


revision = "d7a91c42e610"
down_revision = "c0c0928f17ee"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "notification_outbox",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("event_type", sa.String(length=50), nullable=False),
        sa.Column("anomaly_id", sa.Integer(), nullable=True),
        sa.Column("idempotency_key", sa.String(length=150), nullable=True),
        sa.Column("payload", sa.JSON(), nullable=False),
        sa.Column(
            "status",
            sa.String(length=20),
            nullable=False,
        ),
        sa.Column("attempts", sa.Integer(), nullable=False),
        sa.Column("max_attempts", sa.Integer(), nullable=False),
        sa.Column(
            "available_at",
            sa.DateTime(timezone=True),
            nullable=False,
        ),
        sa.Column(
            "locked_at",
            sa.DateTime(timezone=True),
            nullable=True,
        ),
        sa.Column(
            "sent_at",
            sa.DateTime(timezone=True),
            nullable=True,
        ),
        sa.Column("last_error", sa.Text(), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["anomaly_id"],
            ["anomalies.id"],
            ondelete="SET NULL",
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("idempotency_key"),
    )

    op.create_index(
        "ix_notification_outbox_anomaly_id",
        "notification_outbox",
        ["anomaly_id"],
    )

    op.create_index(
        "ix_notification_outbox_status",
        "notification_outbox",
        ["status"],
    )

    op.create_index(
        "ix_notification_outbox_available_at",
        "notification_outbox",
        ["available_at"],
    )


def downgrade():
    op.drop_index(
        "ix_notification_outbox_available_at",
        table_name="notification_outbox",
    )
    op.drop_index(
        "ix_notification_outbox_status",
        table_name="notification_outbox",
    )
    op.drop_index(
        "ix_notification_outbox_anomaly_id",
        table_name="notification_outbox",
    )
    op.drop_table("notification_outbox")