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


PAYCHANGU_STATUS_MAP = {
    "successful": "success",
    "success": "success",
    "completed": "success",
    "approved": "success",
    "paid": "success",
    "failed": "failed",
    "declined": "failed",
    "cancelled": "failed",
    "canceled": "failed",
    "expired": "failed",
    "pending": "pending",
    "processing": "pending",
}


def map_paychangu_status(raw_status: str) -> str:
    """Map PayChangu status string to internal transaction status."""
    return PAYCHANGU_STATUS_MAP.get((raw_status or "").lower(), "pending")


def parse_payment_status(payload: dict) -> tuple[str | None, str]:
    """Extract transaction reference and normalized status from webhook payload."""
    raw_data = payload.get("data")
    data = raw_data if isinstance(raw_data, dict) else {}
    nested_tx = data.get("transaction") if isinstance(data.get("transaction"), dict) else {}

    # charge_id: mobile money direct charge webhooks (event_type api.charge.payment)
    # — we set charge_id to our transaction reference when initiating.
    reference = (
        data.get("tx_ref")
        or nested_tx.get("tx_ref")
        or data.get("reference")
        or nested_tx.get("reference")
        or data.get("charge_id")
        or nested_tx.get("charge_id")
        or payload.get("tx_ref")
        or payload.get("reference")
        or payload.get("charge_id")
    )
    status = (
        data.get("status")
        or nested_tx.get("status")
        or payload.get("status")
        or ""
    ).lower()

    event_type = (payload.get("event_type") or data.get("event_type") or "").lower()
    if not status and "payment" in event_type:
        if any(k in event_type for k in ("success", "completed", "paid")):
            status = "success"
        elif any(k in event_type for k in ("fail", "cancel", "decline")):
            status = "failed"

    return reference, status


def extract_verify_payment_status(body: dict) -> tuple[str | None, str]:
    """Parse GET /verify-payment/{tx_ref} response."""
    if not isinstance(body, dict):
        return None, "pending"
    data = body.get("data") if isinstance(body.get("data"), dict) else body
    tx_ref = data.get("tx_ref") or body.get("tx_ref")
    status = (
        data.get("status")
        or body.get("status")
        or ""
    ).lower()
    return tx_ref, status


def _float_or_none(value) -> float | None:
    if value is None or value == "":
        return None
    try:
        return float(value)
    except (TypeError, ValueError):
        return None


def extract_verify_payment_details(body: dict) -> dict:
    """Parse charges/amount/channel from PayChangu verify-payment response."""
    if not isinstance(body, dict):
        return {}
    data = body.get("data") if isinstance(body.get("data"), dict) else body
    auth = data.get("authorization") if isinstance(data.get("authorization"), dict) else {}
    return {
        "tx_ref": data.get("tx_ref") or body.get("tx_ref"),
        "status": (data.get("status") or body.get("status") or "").lower(),
        "amount_charged_mwk": _float_or_none(data.get("amount")),
        "paychangu_charges_mwk": _float_or_none(data.get("charges")),
        "currency": data.get("currency"),
        "payment_channel": auth.get("channel"),
        "paychangu_completed_at": auth.get("completed_at"),
    }
