
from datetime import datetime, timezone

from app.extensions import db


class AnomalyEmailLog(db.Model):
    __tablename__ = "anomaly_email_logs"

    id = db.Column(
        db.Integer,
        primary_key=True
    )

    anomaly_id = db.Column(
        db.Integer,
        db.ForeignKey("anomalies.id", ondelete="CASCADE"),
        nullable=False,
        index=True
    )

    user_id = db.Column(
        db.Integer,
        db.ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True
    )

    recipients = db.Column(
        db.JSON,
        nullable=False
    )

    status = db.Column(
        db.String(20),
        nullable=False,
        index=True
    )

    attempted_at = db.Column(
        db.DateTime(timezone=True),
        default=lambda: datetime.now(timezone.utc),
        nullable=False
    )

    sent_at = db.Column(
        db.DateTime(timezone=True),
        nullable=True
    )

    error_message = db.Column(
        db.Text,
        nullable=True
    )

    anomaly = db.relationship(
        "Anomaly",
        backref=db.backref(
            "email_logs",
            lazy=True,
            cascade="all, delete-orphan"
        )
    )

    user = db.relationship(
        "User",
        foreign_keys=[user_id]
    )

    def to_dict(self):
        return {
            "id": self.id,
            "anomaly_id": self.anomaly_id,
            "user_id": self.user_id,
            "user_name": (
                self.user.full_name if self.user else None
            ),
            "recipients": self.recipients,
            "status": self.status,
            "attempted_at": (
                self.attempted_at.isoformat()
                if self.attempted_at else None
            ),
            "sent_at": (
                self.sent_at.isoformat()
                if self.sent_at else None
            ),
            "error_message": self.error_message,
        }
