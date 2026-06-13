"""
WhatsApp Business messaging via Twilio.
Supports free-form replies (24-hour window) and approved Content templates.
"""
import json
import logging
from datetime import datetime, timezone, timedelta
from typing import Any, Optional

from twilio.rest import Client
from twilio.request_validator import RequestValidator

from utils.config import (
    BACKEND_URL,
    SITE_DISPLAY_NAME,
    TWILIO_ACCOUNT_SID,
    TWILIO_AUTH_TOKEN,
    TWILIO_WHATSAPP_FROM,
    TWILIO_WHATSAPP_TEMPLATE_FAILED,
    TWILIO_WHATSAPP_TEMPLATE_REMINDER,
    TWILIO_WHATSAPP_TEMPLATE_TOKEN,
    WHATSAPP_SERVICE_WINDOW_HOURS,
    is_twilio_configured,
)
from utils.database import db

logger = logging.getLogger(__name__)

_client: Optional[Client] = None


def get_twilio_client() -> Optional[Client]:
    global _client
    if not is_twilio_configured():
        return None
    if _client is None:
        _client = Client(TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN)
    return _client


def normalize_whatsapp_address(raw: str) -> str:
    """Normalize Twilio whatsapp:+265... address to E.164 (+265...)."""
    value = (raw or "").strip()
    if value.lower().startswith("whatsapp:"):
        value = value.split(":", 1)[1]
    phone = value.replace(" ", "").replace("-", "")
    if phone and not phone.startswith("+"):
        phone = "+265" + phone.lstrip("0")
    return phone


def to_whatsapp_address(e164_phone: str) -> str:
    phone = normalize_whatsapp_address(e164_phone)
    return f"whatsapp:{phone}"


def verify_twilio_signature(url: str, form_data: dict, signature: Optional[str]) -> bool:
    if not TWILIO_AUTH_TOKEN:
        logger.warning("TWILIO_AUTH_TOKEN not set — skipping webhook signature check")
        return True
    if not signature:
        logger.warning("Twilio webhook missing X-Twilio-Signature header")
        return False
    validator = RequestValidator(TWILIO_AUTH_TOKEN)
    return validator.validate(url, form_data, signature)


async def touch_inbound_session(phone: str) -> None:
    """Record user message time — opens/refreshes the 24-hour service window."""
    normalized = normalize_whatsapp_address(phone)
    now = datetime.now(timezone.utc).isoformat()
    await db.whatsapp_sessions.update_one(
        {"phone": normalized},
        {"$set": {"last_inbound_at": now, "updated_at": now}},
        upsert=True,
    )


async def is_within_service_window(phone: str) -> bool:
    normalized = normalize_whatsapp_address(phone)
    session = await db.whatsapp_sessions.find_one({"phone": normalized}, {"last_inbound_at": 1})
    if not session or not session.get("last_inbound_at"):
        return False
    last = datetime.fromisoformat(session["last_inbound_at"])
    if last.tzinfo is None:
        last = last.replace(tzinfo=timezone.utc)
    return datetime.now(timezone.utc) - last < timedelta(hours=WHATSAPP_SERVICE_WINDOW_HOURS)


def send_whatsapp_message(to_phone: str, body: str) -> bool:
    """Send a free-form WhatsApp message (within 24-hour service window)."""
    client = get_twilio_client()
    if not client:
        logger.warning("Twilio not configured — WhatsApp message not sent to %s", to_phone)
        return False
    if not TWILIO_WHATSAPP_FROM:
        logger.warning("TWILIO_WHATSAPP_FROM not set — WhatsApp message not sent")
        return False
    try:
        message = client.messages.create(
            from_=TWILIO_WHATSAPP_FROM,
            to=to_whatsapp_address(to_phone),
            body=body[:4096],
        )
        logger.info("WhatsApp sent to %s sid=%s status=%s", to_phone, message.sid, message.status)
        return True
    except Exception as exc:
        logger.error("Failed to send WhatsApp to %s: %s", to_phone, exc)
        return False


def send_whatsapp_template(
    to_phone: str,
    content_sid: str,
    variables: dict[str, Any],
) -> bool:
    """Send an approved WhatsApp Content template (works outside 24-hour window)."""
    client = get_twilio_client()
    if not client or not TWILIO_WHATSAPP_FROM:
        return False
    try:
        message = client.messages.create(
            from_=TWILIO_WHATSAPP_FROM,
            to=to_whatsapp_address(to_phone),
            content_sid=content_sid,
            content_variables=json.dumps(variables),
        )
        logger.info(
            "WhatsApp template %s sent to %s sid=%s",
            content_sid,
            to_phone,
            message.sid,
        )
        return True
    except Exception as exc:
        logger.error("Failed to send WhatsApp template to %s: %s", to_phone, exc)
        return False


async def send_whatsapp_outbound(
    to_phone: str,
    body: str,
    *,
    template_sid: Optional[str] = None,
    template_variables: Optional[dict[str, Any]] = None,
) -> bool:
    """
    Prefer free-form inside the service window; fall back to an approved template.
    """
    if await is_within_service_window(to_phone):
        return send_whatsapp_message(to_phone, body)
    if template_sid and template_variables:
        return send_whatsapp_template(to_phone, template_sid, template_variables)
    logger.warning(
        "Outside %sh service window for %s and no template configured — trying free-form",
        WHATSAPP_SERVICE_WINDOW_HOURS,
        to_phone,
    )
    return send_whatsapp_message(to_phone, body)


async def notify_whatsapp_payment_success(tx: dict) -> None:
    """Send token or success message after bill fulfillment."""
    phone = tx.get("whatsapp_phone")
    if not phone or tx.get("channel") != "whatsapp":
        return

    provider = tx.get("provider_code", "utility")
    amount = tx.get("amount", 0)
    reference = tx.get("reference", "")

    if tx.get("token"):
        token = tx["token"]
        units = tx.get("token_units")
        units_line = f"\nUnits: {units}" if units else ""
        body = (
            f"Payment successful — {provider}\n"
            f"Amount: MWK {amount:,.0f}\n"
            f"Reference: {reference}\n\n"
            f"Your token:\n{token}{units_line}\n\n"
            f"Enter this token on your meter. Reply MENU for more services."
        )
        template_vars = {
            "1": provider,
            "2": f"{amount:,.0f}",
            "3": reference,
            "4": token,
            "5": str(units) if units is not None else "",
        }
        await send_whatsapp_outbound(
            phone,
            body,
            template_sid=TWILIO_WHATSAPP_TEMPLATE_TOKEN,
            template_variables=template_vars,
        )
    else:
        body = (
            f"Payment received for {provider} (MWK {amount:,.0f}).\n"
            f"Reference: {reference}\n"
            f"We will send your token shortly. Reply STATUS {reference} to check."
        )
        await send_whatsapp_outbound(phone, body)


async def notify_whatsapp_payment_failed(tx: dict, reason: str = "Payment failed") -> None:
    phone = tx.get("whatsapp_phone")
    if not phone or tx.get("channel") != "whatsapp":
        return
    body = (
        f"{reason}\n"
        f"{tx.get('provider_code', 'Utility')} — MWK {tx.get('amount', 0):,.0f}\n"
        f"Reference: {tx.get('reference', '')}\n\n"
        f"Reply MENU to try again."
    )
    template_vars = {
        "1": reason,
        "2": tx.get("provider_code", "Utility"),
        "3": f"{tx.get('amount', 0):,.0f}",
        "4": tx.get("reference", ""),
    }
    await send_whatsapp_outbound(
        phone,
        body,
        template_sid=TWILIO_WHATSAPP_TEMPLATE_FAILED,
        template_variables=template_vars,
    )


async def send_whatsapp_payment_reminder(tx: dict) -> bool:
    """Remind user to complete a pending WhatsApp checkout (uses template outside 24h window)."""
    phone = tx.get("whatsapp_phone")
    payment_url = tx.get("payment_url")
    if not phone or tx.get("channel") != "whatsapp" or not payment_url:
        return False
    if tx.get("status") not in ("pending", "processing"):
        return False

    provider = tx.get("provider_code", "utility")
    amount = tx.get("amount", 0)
    reference = tx.get("reference", "")
    total = tx.get("total") or amount

    body = (
        f"*{SITE_DISPLAY_NAME} — payment reminder*\n\n"
        f"{provider} — MWK {amount:,.0f} (total MWK {total:,.0f})\n"
        f"Reference: {reference}\n\n"
        f"Complete payment:\n{payment_url}\n\n"
        f"Reply MENU for other services."
    )
    template_vars = {
        "1": provider,
        "2": f"{amount:,.0f}",
        "3": reference,
        "4": payment_url,
    }
    return await send_whatsapp_outbound(
        phone,
        body,
        template_sid=TWILIO_WHATSAPP_TEMPLATE_REMINDER,
        template_variables=template_vars,
    )


async def remind_pending_whatsapp_payments(max_age_minutes: int = 1) -> int:
    """
    Send reminders for pending WhatsApp checkouts (for cron / manual script).
    Returns count of reminders sent.
    """
    cutoff = datetime.now(timezone.utc) - timedelta(minutes=max_age_minutes)
    query = {
        "channel": "whatsapp",
        "status": "pending",
        "payment_url": {"$exists": True, "$ne": None},
        "whatsapp_reminder_sent": {"$ne": True},
        "created_at": {"$lte": cutoff.isoformat()},
    }
    sent = 0
    async for tx in db.transactions.find(query, {"_id": 0}):
        if await send_whatsapp_payment_reminder(tx):
            await db.transactions.update_one(
                {"id": tx["id"]},
                {"$set": {"whatsapp_reminder_sent": True}},
            )
            sent += 1
    return sent


def whatsapp_webhook_url() -> str:
    return f"{BACKEND_URL}/api/webhook/whatsapp/incoming"
