"""
Admin security alerts — emails ADMIN_ALERT_EMAIL when a user fails to log in
or fails to register, so failed attempts show up as a phone notification
(Gmail/Mail app push) in near real-time.

Sending is fire-and-forget: the email is dispatched on a background task so
a slow mail provider never adds latency to the login/register response, and
a mail failure never breaks auth for the user.

Repeated failures from the same source within a short window are collapsed
into a single email (with a repeat count) instead of one email per attempt,
so a brute-force burst or a bot doesn't flood the inbox.
"""
from __future__ import annotations

import asyncio
import logging
import time
from collections import defaultdict
from threading import Lock
from typing import Optional

from fastapi import Request

from services.email_service import send_email_sync
from utils.config import ADMIN_ALERT_EMAIL, ADMIN_SECURITY_ALERTS_ENABLED, SITE_DISPLAY_NAME

logger = logging.getLogger(__name__)

# Repeated failures from the same (event_type, ip) within this window are
# batched — only the count is reported on the next email.
_THROTTLE_SECONDS = 60
_last_sent: dict[str, float] = defaultdict(float)
_pending_count: dict[str, int] = defaultdict(int)
_lock = Lock()

_LABELS = {
    "login_failed": "Failed login attempt",
    "register_failed": "Failed account registration",
}


def _client_ip(request: Optional[Request]) -> str:
    if not request:
        return "unknown"
    fwd = request.headers.get("x-forwarded-for")
    if fwd:
        return fwd.split(",")[0].strip()
    return request.client.host if request.client else "unknown"


def _mask(identifier: str) -> str:
    """Mask an email/phone so it isn't fully exposed in the alert body."""
    if not identifier:
        return "unknown"
    if "@" in identifier:
        local, _, domain = identifier.partition("@")
        prefix = local[:2] if len(local) > 2 else local[:1]
        return f"{prefix}***@{domain}"
    if len(identifier) > 4:
        return f"{'*' * (len(identifier) - 4)}{identifier[-4:]}"
    return identifier


def notify_auth_failure(
    event_type: str,
    *,
    request: Optional[Request] = None,
    identifier: Optional[str] = None,
    reason: str = "",
) -> None:
    """Fire-and-forget alert for a failed login/registration attempt.

    Safe to call from any request handler — never raises and never blocks.
    """
    if not ADMIN_SECURITY_ALERTS_ENABLED or not ADMIN_ALERT_EMAIL:
        return

    ip = _client_ip(request)
    throttle_key = f"{event_type}:{ip}"

    with _lock:
        now = time.time()
        _pending_count[throttle_key] += 1
        last = _last_sent[throttle_key]
        if last and (now - last) < _THROTTLE_SECONDS:
            return  # batched into the count; a later attempt will report it
        count = _pending_count[throttle_key]
        _pending_count[throttle_key] = 0
        _last_sent[throttle_key] = now

    try:
        asyncio.create_task(_send_alert_async(event_type, ip, identifier, reason, count))
    except RuntimeError:
        # No running event loop (e.g. called from a sync context) — skip
        # rather than risk blocking the caller with a sync send.
        logger.debug("No event loop available to send security alert")


async def _send_alert_async(
    event_type: str, ip: str, identifier: Optional[str], reason: str, count: int
) -> None:
    try:
        await asyncio.to_thread(_send_alert_sync, event_type, ip, identifier, reason, count)
    except Exception:
        logger.exception("Failed to send admin security alert email")


def _send_alert_sync(
    event_type: str, ip: str, identifier: Optional[str], reason: str, count: int
) -> None:
    label = _LABELS.get(event_type, event_type)
    subject = f"[{SITE_DISPLAY_NAME}] {label}" + (f" x{count}" if count > 1 else "")
    masked = _mask(identifier or "")
    repeat_line = (
        f'<p>This happened <strong>{count} times</strong> from this IP in the last minute.</p>'
        if count > 1
        else ""
    )
    html_body = f"""
    <html><body style="font-family: system-ui, sans-serif;">
      <h2 style="color:#dc2626;">{label}</h2>
      <p><strong>Account/identifier:</strong> {masked}</p>
      <p><strong>IP address:</strong> {ip}</p>
      <p><strong>Reason:</strong> {reason or 'n/a'}</p>
      {repeat_line}
      <p style="color:#6b7280;font-size:12px;">Automated security alert — {SITE_DISPLAY_NAME}</p>
    </body></html>
    """
    sent = send_email_sync(ADMIN_ALERT_EMAIL, subject, html_body)
    if not sent:
        logger.warning("Security alert email not sent (email not configured or send failed)")
