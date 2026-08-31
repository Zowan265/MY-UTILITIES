"""WhatsApp Cloud API webhook — bill-pay chatbot."""
from __future__ import annotations

import json
import logging

from fastapi import APIRouter, BackgroundTasks, HTTPException, Query, Request, Response

from services.whatsapp_bot import extract_inbound_messages, process_and_reply
from utils.config import WHATSAPP_VERIFY_TOKEN, is_whatsapp_configured
from utils.rate_limit import enforce_ip_rate
from utils.whatsapp import verify_meta_signature

logger = logging.getLogger(__name__)
router = APIRouter(tags=["WhatsApp"])


@router.get("/whatsapp/webhook")
async def verify_whatsapp_webhook(
    hub_mode: str = Query("", alias="hub.mode"),
    hub_verify_token: str = Query("", alias="hub.verify_token"),
    hub_challenge: str = Query("", alias="hub.challenge"),
):
    """Meta webhook verification handshake."""
    if hub_mode != "subscribe" or not hub_challenge:
        raise HTTPException(status_code=400, detail="Invalid webhook verification request")
    if not WHATSAPP_VERIFY_TOKEN or hub_verify_token != WHATSAPP_VERIFY_TOKEN:
        raise HTTPException(status_code=403, detail="WhatsApp verify token mismatch")
    return Response(content=hub_challenge, media_type="text/plain")


@router.post("/whatsapp/webhook")
async def receive_whatsapp_webhook(request: Request, background_tasks: BackgroundTasks):
    """Ack immediately, then process messages in the background (Meta retries fast)."""
    enforce_ip_rate(request, "whatsapp-webhook", limit=120, window_seconds=60)
    raw = await request.body()
    signature = request.headers.get("x-hub-signature-256") or request.headers.get("X-Hub-Signature-256")
    if not verify_meta_signature(raw, signature):
        raise HTTPException(status_code=401, detail="Invalid WhatsApp signature")

    try:
        payload = json.loads(raw.decode("utf-8") or "{}")
    except Exception:
        raise HTTPException(status_code=400, detail="Invalid JSON")

    if payload.get("object") not in (None, "whatsapp_business_account"):
        return {"status": "ignored"}

    background_tasks.add_task(_dispatch_inbound, payload)
    return {"status": "ok"}


async def _dispatch_inbound(payload: dict) -> None:
    if not is_whatsapp_configured():
        logger.info("WhatsApp inbound ignored — Cloud API is not configured")
        return
    try:
        messages = extract_inbound_messages(payload)
        for msg in messages:
            await process_and_reply(
                msg["wa_id"],
                msg.get("text") or "",
                button_id=msg.get("button_id"),
                profile_name=msg.get("profile_name"),
                message_id=msg.get("message_id"),
            )
    except Exception:
        logger.exception("WhatsApp inbound processing failed")
