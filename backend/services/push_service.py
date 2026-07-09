"""
Push notification delivery — persists in-app notifications and dispatches
Web Push (VAPID) when the user has subscribed.
"""
from __future__ import annotations

import asyncio
import json
import logging
import uuid
from datetime import datetime, timezone
from typing import Any, Optional

from utils.database import db
from utils.config import VAPID_PRIVATE_KEY, VAPID_PUBLIC_KEY, VAPID_CONTACT_EMAIL

logger = logging.getLogger(__name__)


async def create_and_deliver_notification(
    user_id: str,
    title: str,
    message: str,
    notification_type: str,
    data: Optional[dict[str, Any]] = None,
) -> dict[str, Any]:
    """Create an in-app notification and attempt push delivery."""
    notification = {
        "id": str(uuid.uuid4()),
        "user_id": user_id,
        "title": title,
        "message": message,
        "type": notification_type,
        "data": data or {},
        "is_read": False,
        "created_at": datetime.now(timezone.utc).isoformat(),
    }
    await db.notifications.insert_one(notification)
    await deliver_push(user_id, notification)
    return notification


async def deliver_push(user_id: str, notification: dict[str, Any]) -> None:
    """Send Web Push when configured; never raises."""
    if not VAPID_PRIVATE_KEY or not VAPID_PUBLIC_KEY:
        return

    try:
        settings = await db.notification_settings.find_one({"user_id": user_id}, {"_id": 0})
        subscription = (settings or {}).get("push_subscription")
        if not subscription:
            return
        await asyncio.to_thread(_send_web_push_sync, subscription, notification)
    except Exception:
        logger.exception("Push delivery failed for user %s", user_id)


def _send_web_push_sync(subscription: dict, notification: dict[str, Any]) -> None:
    from pywebpush import webpush, WebPushException

    payload = json.dumps(
        {
            "title": notification.get("title"),
            "body": notification.get("message"),
            "type": notification.get("type"),
            "data": notification.get("data") or {},
            "notification_id": notification.get("id"),
        }
    )
    try:
        webpush(
            subscription_info=subscription,
            data=payload,
            vapid_private_key=VAPID_PRIVATE_KEY,
            vapid_claims={"sub": f"mailto:{VAPID_CONTACT_EMAIL}"},
        )
    except WebPushException as exc:
        logger.warning("Web push rejected: %s", exc)
