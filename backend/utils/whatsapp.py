"""WhatsApp Cloud API helpers: phone normalization and webhook signatures."""
from __future__ import annotations

import hashlib
import hmac
import logging
import re

from utils.config import IS_PRODUCTION, WHATSAPP_APP_SECRET

logger = logging.getLogger(__name__)

PIN_LEAK_RE = re.compile(
    r"(?i)\b(pin|password|passcode|otp)\b.{0,16}\b\d{4,6}\b"
)
AMOUNT_RE = re.compile(
    r"(?i)^\s*(?:mwk|mk|k)?\s*([\d]{1,3}(?:[,\s]\d{3})*|\d+)(?:\.\d{1,2})?\s*(?:mwk|mk|k)?\s*$"
)


def digits_only(value: str) -> str:
    return "".join(c for c in (value or "") if c.isdigit())


def wa_id_to_e164(wa_id: str) -> str:
    """Convert a Meta wa_id (e.g. 265991234567) to +265... E.164."""
    digits = digits_only(wa_id)
    if digits.startswith("265"):
        return f"+{digits}"
    if digits.startswith("0") and len(digits) == 10:
        return f"+265{digits[1:]}"
    if len(digits) == 9:
        return f"+265{digits}"
    if digits:
        return f"+{digits}"
    return ""


def wa_id_to_local_momo(wa_id: str) -> str:
    """PayChangu mobile-money format: 0991234567."""
    digits = digits_only(wa_id)
    if digits.startswith("265") and len(digits) >= 12:
        return "0" + digits[3:]
    if digits.startswith("0") and len(digits) == 10:
        return digits
    if len(digits) == 9:
        return "0" + digits
    return digits


def wa_id_for_graph(wa_id: str) -> str:
    """Graph API `to` field: digits, no plus."""
    return digits_only(wa_id)


def looks_like_pin_leak(text: str) -> bool:
    return bool(PIN_LEAK_RE.search(text or ""))


def parse_amount_mwk(text: str) -> float | None:
    """Parse a bill amount in MWK from chat text. Returns None if unusable."""
    raw = (text or "").strip()
    match = AMOUNT_RE.match(raw)
    if not match:
        return None
    number = match.group(1).replace(",", "").replace(" ", "")
    try:
        amount = float(number)
    except ValueError:
        return None
    if amount <= 0:
        return None
    return amount


def verify_meta_signature(payload_body: bytes, signature_header: str | None) -> bool:
    """Verify X-Hub-Signature-256 (sha256=<hex>) using WHATSAPP_APP_SECRET.

    Production with WhatsApp enabled must fail closed when the secret is missing.
    Local/dev without a secret skips the check so webhook setup can be tested.
    """
    if not WHATSAPP_APP_SECRET:
        if IS_PRODUCTION:
            logger.error("WHATSAPP_APP_SECRET is not set — rejecting WhatsApp webhook")
            return False
        logger.warning("WHATSAPP_APP_SECRET not set — skipping WhatsApp signature check")
        return True
    if not signature_header:
        logger.warning("WhatsApp webhook missing X-Hub-Signature-256")
        return False
    value = signature_header.strip()
    if value.lower().startswith("sha256="):
        value = value[7:]
    computed = hmac.new(
        WHATSAPP_APP_SECRET.encode("utf-8"),
        payload_body,
        hashlib.sha256,
    ).hexdigest()
    return hmac.compare_digest(computed, value)
