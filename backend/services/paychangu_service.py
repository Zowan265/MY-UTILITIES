"""
PayChangu API integration — billers, validation, and payment helpers.
Docs: https://developer.paychangu.com/docs/bill-payments
"""
import logging
from typing import Any, Optional

import httpx

from utils.config import (
    DEMO_MODE,
    PAYCHANGU_BASE_URL,
    PAYCHANGU_SECRET_KEY,
    is_paychangu_configured,
)
from utils.database import db

logger = logging.getLogger(__name__)

# Map internal provider codes to PayChangu biller IDs
PROVIDER_TO_BILLER = {
    "ESCOM": "escom",
    "LWB": "llwb",
    "LLWB": "llwb",
    "BWB": "bwb",
    "NRWB": "nrwb",
    "NRW": "nrwb",
    "DSTV": "dstv",
    "GOTV": "gotv",
    "STARTIMES": "startimes",
}

BILLERS_REQUIRING_AMOUNT = {"escom", "mra"}


def _auth_headers() -> dict:
    return {
        "Authorization": f"Bearer {PAYCHANGU_SECRET_KEY}",
        "Content-Type": "application/json",
        "Accept": "application/json",
    }


async def _providers_as_billers() -> list[dict]:
    """Fallback billers from MongoDB providers when PayChangu API is unavailable."""
    providers = await db.providers.find({}, {"_id": 0}).to_list(100)
    billers = []
    for p in providers:
        code = (p.get("code") or "").upper()
        biller_id = PROVIDER_TO_BILLER.get(code, code.lower())
        billers.append({
            "biller_id": biller_id,
            "name": p.get("name", code),
            "type": p.get("type", "utility"),
            "validation_required": True,
            "provider_code": code,
            "min_amount": p.get("min_amount"),
            "max_amount": p.get("max_amount"),
            "source": "local",
        })
    return billers


async def get_billers() -> dict:
    """Return available billers (PayChangu API with local fallback)."""
    local = await _providers_as_billers()

    if not is_paychangu_configured():
        return {
            "success": True,
            "billers": local,
            "count": len(local),
            "source": "local",
            "paychangu_configured": False,
        }

    try:
        async with httpx.AsyncClient(timeout=30.0) as client:
            response = await client.get(
                f"{PAYCHANGU_BASE_URL}/bills/getBillers",
                headers=_auth_headers(),
            )
        if response.status_code == 200:
            data = response.json()
            raw = data.get("data") or data.get("billers") or data
            if isinstance(raw, list) and raw:
                billers = []
                for item in raw:
                    if isinstance(item, dict):
                        billers.append({
                            "biller_id": item.get("biller_id") or item.get("biller") or item.get("id", ""),
                            "name": item.get("name", ""),
                            "type": item.get("type", item.get("category", "utility")),
                            "validation_required": item.get("validation_required", True),
                            "source": "paychangu",
                        })
                    else:
                        billers.append({"biller_id": str(item), "name": str(item), "source": "paychangu"})
                return {
                    "success": True,
                    "billers": billers,
                    "count": len(billers),
                    "source": "paychangu",
                    "paychangu_configured": True,
                }
        logger.warning("PayChangu getBillers returned %s: %s", response.status_code, response.text[:200])
    except Exception as e:
        logger.error("PayChangu getBillers failed: %s", e)

    return {
        "success": True,
        "billers": local,
        "count": len(local),
        "source": "local_fallback",
        "paychangu_configured": True,
    }


async def validate_bill(
    biller_id: str,
    account_number: str,
    amount: Optional[float] = None,
    account_type: Optional[str] = None,
) -> dict:
    """Validate a bill/meter account with PayChangu or local demo rules."""
    biller = biller_id.lower().strip()
    account = account_number.strip()

    if not account:
        return {"success": False, "valid": False, "message": "Account number is required"}

    if DEMO_MODE or not is_paychangu_configured():
        valid = len(account) >= 6
        return {
            "success": True,
            "valid": valid,
            "message": "Validated (demo/local)" if valid else "Invalid account format",
            "demo_mode": True,
            "data": {"account": account, "biller_id": biller},
        }

    payload: dict[str, Any] = {"biller": biller, "account": account}
    if amount is not None:
        payload["amount"] = amount
    if account_type:
        payload["account_type"] = account_type
    if biller in BILLERS_REQUIRING_AMOUNT and amount is None:
        return {
            "success": False,
            "valid": False,
            "message": f"Amount is required for biller '{biller}'",
        }

    try:
        async with httpx.AsyncClient(timeout=30.0) as client:
            response = await client.post(
                f"{PAYCHANGU_BASE_URL}/bills/validate",
                json=payload,
                headers=_auth_headers(),
            )
        body = response.json() if response.content else {}
        if response.status_code == 200:
            valid = body.get("valid", body.get("success", True))
            if isinstance(body.get("data"), dict) and "valid" in body["data"]:
                valid = body["data"]["valid"]
            return {
                "success": True,
                "valid": bool(valid),
                "message": body.get("message", "Validation complete"),
                "data": body.get("data", body),
            }
        return {
            "success": False,
            "valid": False,
            "message": body.get("message", "Validation failed"),
            "detail": body,
        }
    except httpx.TimeoutException:
        return {"success": False, "valid": False, "message": "PayChangu validation timeout"}
    except Exception as e:
        logger.error("PayChangu validate error: %s", e)
        return {"success": False, "valid": False, "message": "Validation service unavailable"}
