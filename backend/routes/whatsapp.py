"""
WhatsApp Business API routes (Twilio webhooks).
"""
import logging

from fastapi import APIRouter, HTTPException, Request
from fastapi.responses import Response

from services.whatsapp_bot import handle_whatsapp_message
from services.whatsapp_service import (
    remind_pending_whatsapp_payments,
    send_whatsapp_message,
    touch_inbound_session,
    verify_twilio_signature,
)
from utils.config import WHATSAPP_BUSINESS_NUMBER, integration_status, is_twilio_configured

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/whatsapp", tags=["WhatsApp"])
webhook_router = APIRouter(tags=["WhatsApp Webhooks"])


@router.get("/status")
async def whatsapp_status():
    """WhatsApp / Twilio integration status for ops checks."""
    status = integration_status()
    return {
        "success": True,
        "configured": is_twilio_configured(),
        "business_number": WHATSAPP_BUSINESS_NUMBER,
        "webhook_url": status.get("whatsapp_webhook_url"),
        "setup_notes": [
            "Set TWILIO_ACCOUNT_SID and TWILIO_AUTH_TOKEN in backend/.env",
            f"Configure Twilio inbound webhook: POST {status.get('whatsapp_webhook_url')}",
            "Register +265994123079 as a WhatsApp sender in Twilio Console",
            "Users must register at the site with the same phone number as WhatsApp",
            "Set Content template SIDs for outbound reminders outside the 24-hour window",
            "See backend/docs/WHATSAPP_SETUP.md for sandbox testing",
        ],
        "templates": status.get("whatsapp_templates"),
        "pin_required": status.get("whatsapp_pin_required"),
    }


@router.post("/remind-pending")
async def whatsapp_remind_pending(max_age_minutes: int = 1):
    """
    Send payment reminders for pending WhatsApp checkouts (ops / cron).
    Requires templates configured for users outside the 24-hour window.
    """
    if not is_twilio_configured():
        return {"success": False, "message": "Twilio not configured", "sent": 0}
    sent = await remind_pending_whatsapp_payments(max_age_minutes=max_age_minutes)
    return {"success": True, "sent": sent}


async def _process_whatsapp_webhook(request: Request) -> Response:
    form = await request.form()
    form_dict = {key: form.get(key) for key in form.keys()}
    signature = request.headers.get("X-Twilio-Signature")
    webhook_url = str(request.url)

    if not verify_twilio_signature(webhook_url, form_dict, signature):
        logger.warning("Invalid Twilio signature for WhatsApp webhook")
        raise HTTPException(status_code=403, detail="Invalid signature")

    from_address = form_dict.get("From") or ""
    body = form_dict.get("Body") or ""
    message_sid = form_dict.get("MessageSid")
    num_media = form_dict.get("NumMedia", "0")

    if num_media and str(num_media) != "0":
        reply = "Please send text only (meter number, amount, or MENU)."
    else:
        logger.info("WhatsApp inbound from=%s sid=%s", from_address, message_sid)
        await touch_inbound_session(from_address)
        reply = await handle_whatsapp_message(from_address, body)

    send_whatsapp_message(from_address, reply)
    return Response(status_code=204)


@router.post("/webhook/incoming")
async def whatsapp_incoming_webhook(request: Request):
    """Alternate webhook path: /api/whatsapp/webhook/incoming"""
    return await _process_whatsapp_webhook(request)


@webhook_router.post("/webhook/whatsapp/incoming")
async def whatsapp_incoming_canonical(request: Request):
    """Primary Twilio webhook: /api/webhook/whatsapp/incoming"""
    return await _process_whatsapp_webhook(request)
