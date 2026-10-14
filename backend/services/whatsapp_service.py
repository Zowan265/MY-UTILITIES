"""Send WhatsApp Cloud API messages (text, buttons, lists)."""
from __future__ import annotations

import logging
from dataclasses import dataclass, field
from typing import Optional

import httpx

from utils.config import (
    WHATSAPP_ACCESS_TOKEN,
    WHATSAPP_GRAPH_VERSION,
    WHATSAPP_PHONE_NUMBER_ID,
    is_whatsapp_configured,
)
from utils.whatsapp import wa_id_for_graph

logger = logging.getLogger(__name__)

GRAPH_BASE = "https://graph.facebook.com"


@dataclass
class OutgoingMessage:
    text: str
    buttons: list[tuple[str, str]] = field(default_factory=list)  # (id, title ≤20)
    list_button: Optional[str] = None
    list_section_title: Optional[str] = None
    list_rows: list[tuple[str, str, str]] = field(default_factory=list)  # id, title, desc
    preview_url: bool = False


async def send_outgoing(wa_id: str, message: OutgoingMessage) -> bool:
    """Send one outbound message. Falls back to plain text if interactive fails."""
    if message.list_rows and message.list_button:
        ok = await send_list(
            wa_id,
            body=message.text,
            button=message.list_button,
            section_title=message.list_section_title or "Options",
            rows=message.list_rows,
        )
        if ok:
            return True
    if message.buttons:
        ok = await send_buttons(wa_id, body=message.text, buttons=message.buttons)
        if ok:
            return True
    return await send_text(wa_id, message.text, preview_url=message.preview_url)


async def send_text(wa_id: str, body: str, *, preview_url: bool = False) -> bool:
    payload = {
        "messaging_product": "whatsapp",
        "to": wa_id_for_graph(wa_id),
        "type": "text",
        "text": {"body": body[:4096], "preview_url": preview_url},
    }
    return await _post_message(payload)


async def send_buttons(wa_id: str, body: str, buttons: list[tuple[str, str]]) -> bool:
    action_buttons = []
    for btn_id, title in buttons[:3]:
        action_buttons.append(
            {
                "type": "reply",
                "reply": {"id": str(btn_id)[:256], "title": str(title)[:20]},
            }
        )
    payload = {
        "messaging_product": "whatsapp",
        "to": wa_id_for_graph(wa_id),
        "type": "interactive",
        "interactive": {
            "type": "button",
            "body": {"text": body[:1024]},
            "action": {"buttons": action_buttons},
        },
    }
    return await _post_message(payload)


async def send_list(
    wa_id: str,
    *,
    body: str,
    button: str,
    section_title: str,
    rows: list[tuple[str, str, str]],
) -> bool:
    formatted = []
    for row_id, title, desc in rows[:10]:
        item = {"id": str(row_id)[:200], "title": str(title)[:24]}
        if desc:
            item["description"] = str(desc)[:72]
        formatted.append(item)
    payload = {
        "messaging_product": "whatsapp",
        "to": wa_id_for_graph(wa_id),
        "type": "interactive",
        "interactive": {
            "type": "list",
            "body": {"text": body[:1024]},
            "action": {
                "button": button[:20],
                "sections": [{"title": section_title[:24], "rows": formatted}],
            },
        },
    }
    return await _post_message(payload)


async def _post_message(payload: dict) -> bool:
    if not is_whatsapp_configured():
        logger.info("WhatsApp not configured — skip send to %s", payload.get("to"))
        return False
    url = (
        f"{GRAPH_BASE}/{WHATSAPP_GRAPH_VERSION}/"
        f"{WHATSAPP_PHONE_NUMBER_ID}/messages"
    )
    try:
        async with httpx.AsyncClient(timeout=20.0) as client:
            response = await client.post(
                url,
                json=payload,
                headers={
                    "Authorization": f"Bearer {WHATSAPP_ACCESS_TOKEN}",
                    "Content-Type": "application/json",
                },
            )
        if response.status_code in (200, 201):
            return True
        logger.warning(
            "WhatsApp send failed (%s): %s",
            response.status_code,
            (response.text or "")[:300],
        )
        return False
    except httpx.TimeoutException:
        logger.warning("WhatsApp send timed out")
        return False
    except Exception:
        logger.exception("WhatsApp send error")
        return False
