
import base64
import json
import os
import re
import mimetypes
import urllib.request
import urllib.error

from datetime import datetime, timezone
from email.utils import parseaddr
from pathlib import Path
from zoneinfo import ZoneInfo

from flask import current_app

from app.extensions import db
from app.models import (
    Category,
    Sector,
    User,
    AnomalyEmailLog,
)


_EMAIL_RE = re.compile(
    r"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@"
    r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?"
    r"(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+$"
)

MAX_RECIPIENTS = 20
MAX_ATTACHMENTS = 10

DEFAULT_APPS_SCRIPT_URL = (
    "https://script.google.com/macros/s/"
    "AKfycbwlZTlwDvy3tEhr_S_9TjuQbWJL_koyKX_2dMiPLk88pTUCXbrvdsm_DoRz10NxfFZp/exec"
)


def _format_datetime(value):
    if value is None:
        return "Non renseignée"

    if value.tzinfo is None:
        value = value.replace(tzinfo=timezone.utc)

    return value.astimezone(
        ZoneInfo("Africa/Casablanca")
    ).strftime("%d/%m/%Y à %H:%M:%S")


def _validated_recipients(recipients):
    if not isinstance(recipients, list) or not recipients:
        raise ValueError(
            "Veuillez saisir au moins une adresse e-mail."
        )

    if len(recipients) > MAX_RECIPIENTS:
        raise ValueError(
            f"Maximum {MAX_RECIPIENTS} destinataires autorisés."
        )

    cleaned = []

    for item in recipients:
        if not isinstance(item, str):
            raise ValueError("Une adresse e-mail est invalide.")

        address = item.strip()
        parsed = parseaddr(address)[1]

        if (
            not parsed
            or parsed != address
            or not _EMAIL_RE.fullmatch(address)
        ):
            raise ValueError(
                f"Adresse e-mail invalide : {address or 'vide'}."
            )

        if address.lower() not in {
            value.lower() for value in cleaned
        }:
            cleaned.append(address)

    return cleaned


def _safe_attachment_path(upload_folder, relative_path):
    root = Path(upload_folder).resolve()
    candidate = (root / relative_path).resolve()

    try:
        candidate.relative_to(root)
    except ValueError:
        current_app.logger.warning(
            "Photo ignorée : chemin hors du dossier uploads."
        )
        return None

    return candidate if candidate.is_file() else None


def _send_with_apps_script(payload):
    script_url = (
        current_app.config.get("APPS_SCRIPT_URL")
        or os.environ.get("APPS_SCRIPT_URL")
        or DEFAULT_APPS_SCRIPT_URL
    )

    api_token = (
        current_app.config.get("APPS_SCRIPT_API_TOKEN")
        or os.environ.get("APPS_SCRIPT_API_TOKEN")
    )

    if not api_token:
        raise RuntimeError(
            "Le secret APPS_SCRIPT_API_TOKEN est absent du serveur."
        )

    payload["token"] = api_token

    request_data = json.dumps(
        payload,
        ensure_ascii=False
    ).encode("utf-8")

    req = urllib.request.Request(
        script_url,
        data=request_data,
        headers={
            "Content-Type": "application/json; charset=utf-8",
            "Accept": "application/json",
        },
        method="POST",
    )

    with urllib.request.urlopen(req, timeout=45) as response:
        response_text = response.read().decode("utf-8")

    try:
        result = json.loads(response_text)
    except json.JSONDecodeError:
        raise RuntimeError(
            "Réponse invalide reçue de Google Apps Script."
        )

    if not isinstance(result, dict) or not result.get("success"):
        error_message = (
            result.get("message", "Erreur inconnue")
            if isinstance(result, dict)
            else "Réponse invalide du service e-mail."
        )
        raise RuntimeError(error_message)

    return result


def _recipients_for_log(recipients):
    if not isinstance(recipients, list):
        return []

    return [
        item.strip()
        for item in recipients
        if isinstance(item, str) and item.strip()
    ]


def _save_email_log(
    anomaly,
    user,
    recipients,
    status,
    error_message=None,
):
    log_entry = AnomalyEmailLog(
        anomaly_id=anomaly.id,
        user_id=user.id if user else None,
        recipients=_recipients_for_log(recipients),
        status=status,
        attempted_at=datetime.now(timezone.utc),
        sent_at=(
            datetime.now(timezone.utc)
            if status == "SENT"
            else None
        ),
        error_message=error_message,
    )

    db.session.add(log_entry)
    db.session.commit()


def send_manual_anomaly_email(anomaly, recipients, user=None):
    """
    Envoi manuel d'une anomalie via Google Apps Script.

    Chaque tentative est enregistrée dans anomaly_email_logs,
    qu'elle soit réussie ou échouée.
    """

    to_recipients = _recipients_for_log(recipients)

    try:
        to_recipients = _validated_recipients(recipients)

        sector = db.session.get(Sector, anomaly.sector_id)
        category = db.session.get(Category, anomaly.category_id)
        technician = db.session.get(User, anomaly.technician_id)

        sector_name = (
            sector.name if sector else "Non renseigné"
        )
        category_name = (
            category.name if category else "Non renseignée"
        )
        technician_name = (
            technician.full_name
            if technician
            else "Non renseigné"
        )

        latitude = (
            str(anomaly.latitude)
            if anomaly.latitude is not None
            else "Non renseignée"
        )

        longitude = (
            str(anomaly.longitude)
            if anomaly.longitude is not None
            else "Non renseignée"
        )

        maps_url = None

        if (
            anomaly.latitude is not None
            and anomaly.longitude is not None
        ):
            maps_url = (
                "https://www.google.com/maps?q="
                f"{anomaly.latitude},{anomaly.longitude}"
            )

        subject = (
            f"[ZÉRO ANOMALIE] {anomaly.reference} - {sector_name}"
        )

        body = f"""Bonjour,

Veuillez trouver ci-dessous les informations de l'anomalie réseau.

RÉFÉRENCE : {anomaly.reference}
Titre : {anomaly.title}
Catégorie : {category_name}
Secteur : {sector_name}
Technicien déclarant : {technician_name}
Date de déclaration : {_format_datetime(anomaly.created_at)}
Statut : {anomaly.status}

LOCALISATION
Adresse : {anomaly.location_address or "Non renseignée"}
Latitude : {latitude}
Longitude : {longitude}
Google Maps : {maps_url or "Coordonnées non renseignées"}

DESCRIPTION
{anomaly.description or "Aucune description"}

Les photos initiales disponibles sont jointes à ce message.

Cordialement,
Application ZÉRO ANOMALIE
"""

        attachments = []
        upload_folder = current_app.config["UPLOAD_FOLDER"]

        for photo in anomaly.photos:
            if photo.photo_type != "AVANT":
                continue

            path = _safe_attachment_path(
                upload_folder,
                photo.file_path,
            )

            if not path:
                current_app.logger.warning(
                    "Photo initiale ignorée pour %s : %s",
                    anomaly.reference,
                    photo.file_path,
                )
                continue

            if len(attachments) >= MAX_ATTACHMENTS:
                current_app.logger.warning(
                    "Limite de %s pièces jointes atteinte pour %s.",
                    MAX_ATTACHMENTS,
                    anomaly.reference,
                )
                break

            mime_type, _ = mimetypes.guess_type(path.name)

            if not mime_type:
                mime_type = "application/octet-stream"

            with path.open("rb") as file_handle:
                encoded_file = base64.b64encode(
                    file_handle.read()
                ).decode("ascii")

            attachments.append({
                "filename": path.name,
                "mimeType": mime_type,
                "base64": encoded_file,
            })

        payload = {
            "recipients": to_recipients,
            "subject": subject,
            "body": body,
            "attachments": attachments,
        }

        _send_with_apps_script(payload)

        try:
            _save_email_log(
                anomaly=anomaly,
                user=user,
                recipients=to_recipients,
                status="SENT",
            )
        except Exception:
            db.session.rollback()
            current_app.logger.exception(
                "E-mail envoyé mais historique non enregistré pour %s.",
                anomaly.reference,
            )
            return (
                True,
                "E-mail envoyé, mais son historique n'a pas pu être enregistré."
            )

        current_app.logger.info(
            "E-mail manuel envoyé pour %s à %s (%s photo(s)).",
            anomaly.reference,
            ", ".join(to_recipients),
            len(attachments),
        )

        return (
            True,
            f"E-mail envoyé à {len(to_recipients)} destinataire(s).",
        )

    except Exception as error:
        error_message = str(error)

        try:
            _save_email_log(
                anomaly=anomaly,
                user=user,
                recipients=to_recipients,
                status="FAILED",
                error_message=error_message,
            )
        except Exception:
            db.session.rollback()
            current_app.logger.exception(
                "Impossible d'enregistrer l'échec d'envoi pour %s.",
                getattr(anomaly, "reference", "inconnue"),
            )

        if isinstance(error, ValueError):
            return False, error_message

        if isinstance(error, urllib.error.HTTPError):
            current_app.logger.error(
                "Erreur HTTP Apps Script : %s",
                error.code,
            )
            return (
                False,
                "Le service Google Apps Script a refusé la requête.",
            )

        current_app.logger.exception(
            "Échec de l'envoi manuel pour l'anomalie %s.",
            getattr(anomaly, "reference", "inconnue"),
        )

        return (
            False,
            "Échec de l'envoi. Vérifiez le secret Apps Script "
            "et les journaux du serveur.",
        )
