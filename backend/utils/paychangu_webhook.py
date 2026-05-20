"""
PayChangu webhook signature verification.
https://developer.paychangu.com/docs/webhooks
"""
import hashlib
import hmac
import logging

logger = logging.getLogger(__name__)


def verify_signature(payload_body: bytes, signature: str | None, webhook_secret: str | None) -> bool:
    """Verify PayChangu Signature header (SHA-256 HMAC of raw body)."""
    if not webhook_secret:
        logger.warning("PAYCHANGU_WEBHOOK_SECRET not set — skipping webhook signature check")
        return True
    if not signature:
        logger.warning("PayChangu webhook missing Signature header")
        return False
    computed = hmac.new(
        webhook_secret.encode("utf-8"),
        payload_body,
        hashlib.sha256,
    ).hexdigest()
    return hmac.compare_digest(computed, signature.strip())


def parse_payment_status(payload: dict) -> tuple[str | None, str]:
    """Extract transaction reference and normalized status from webhook payload."""
    data = payload.get("data") if isinstance(payload.get("data"), dict) else payload
    reference = (
        data.get("tx_ref")
        or data.get("reference")
        or payload.get("tx_ref")
        or payload.get("reference")
    )
    status = (data.get("status") or payload.get("status") or "").lower()
    return reference, status
