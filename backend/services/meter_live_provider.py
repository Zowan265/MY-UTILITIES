"""
Live meter status via PayChangu /bills/validate (Option A).
"""
import logging
from typing import Optional

from services.paychangu_service import (
    BILLERS_REQUIRING_AMOUNT,
    DEMO_MODE,
    PROVIDER_TO_BILLER,
    parse_validate_meter_status,
    provider_to_biller,
    validate_bill,
)
from utils.config import is_paychangu_configured

logger = logging.getLogger(__name__)

# Minimum amount for ESCOM validate (PayChangu requirement)
DEFAULT_VALIDATE_AMOUNTS = {
    "escom": 1000,
    "mra": 1000,
    "masm": 1000,
}

LIVE_SYNC_PROVIDERS = frozenset(PROVIDER_TO_BILLER.keys())


def supports_live_sync(provider_code: str) -> bool:
    return (provider_code or "").upper() in LIVE_SYNC_PROVIDERS


def _default_validate_amount(biller: str) -> Optional[float]:
    return DEFAULT_VALIDATE_AMOUNTS.get(biller.lower())


async def fetch_live_meter_status(
    provider_code: str,
    meter_number: str,
    *,
    amount: Optional[float] = None,
) -> dict:
    """
    Query PayChangu validate for meter account status.
    May return balance_units / amount_due when exposed by the biller.
    """
    account = (meter_number or "").strip()
    code = (provider_code or "").upper()
    if not account:
        return {"success": False, "message": "Meter number is required"}
    if not supports_live_sync(code):
        return {
            "success": False,
            "message": f"Live sync is not supported for {code}",
        }

    biller = provider_to_biller(code)
    validate_amount = amount
    if validate_amount is None and biller in BILLERS_REQUIRING_AMOUNT:
        validate_amount = _default_validate_amount(biller)

    result = await validate_bill(
        biller_id=biller,
        account_number=account,
        amount=validate_amount,
    )

    if not result.get("success"):
        return {
            "success": False,
            "message": result.get("message", "PayChangu validation failed"),
            "valid": False,
        }

    if not result.get("valid"):
        return {
            "success": False,
            "valid": False,
            "message": result.get("message", "Invalid meter account"),
        }

    status = parse_validate_meter_status(
        {
            "valid": result.get("valid"),
            "message": result.get("message"),
            "data": result.get("data") or {},
            "customer_name": result.get("customer_name"),
        }
    )
    if result.get("customer_name") and not status.get("customer_name"):
        status["customer_name"] = result["customer_name"]

    balance_source = "live" if status.get("has_live_balance") else "none"
    if result.get("validation_degraded"):
        balance_source = "degraded"

    raw = status.get("raw") or {}
    logger.info(
        "PayChangu live validate %s/%s: valid=%s balance=%s name=%s keys=%s",
        code,
        account[:4] + "***",
        status.get("valid"),
        status.get("balance_units"),
        status.get("customer_name"),
        list(raw.keys()) if isinstance(raw, dict) else [],
    )

    return {
        "success": True,
        "valid": True,
        "source": "paychangu_validate",
        "balance_source": balance_source,
        "customer_name": status.get("customer_name"),
        "balance_units": status.get("balance_units"),
        "balance_amount": status.get("balance_amount"),
        "current_reading": status.get("current_reading"),
        "has_live_balance": status.get("has_live_balance", False),
        "validation_degraded": bool(result.get("validation_degraded")),
        "demo_mode": bool(result.get("demo_mode") or DEMO_MODE or not is_paychangu_configured()),
        "message": result.get("message", "Validation complete"),
        "raw": status.get("raw") or {},
    }
