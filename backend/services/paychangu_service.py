"""
PayChangu API integration — billers, validation, and payment helpers.
Docs: https://developer.paychangu.com/docs/bill-payments
"""
import asyncio
import logging
import re
import time
import uuid
from datetime import datetime, timezone
from typing import Any, Optional

import httpx

from utils.config import (
    DEMO_MODE,
    PAYCHANGU_AUTO_SETTLE_COLLECTION,
    PAYCHANGU_BASE_URL,
    PAYCHANGU_SECRET_KEY,
    PAYCHANGU_SETTLE_COLLECTION_PATH,
    is_paychangu_configured,
)
from utils.database import db

logger = logging.getLogger(__name__)

# Map internal provider codes to PayChangu biller IDs
PROVIDER_TO_BILLER = {
    "ESCOM": "escom",
    "ESCOM_PREPAID": "escom",
    "ESCOM_POSTPAID": "escom",
    "LWB": "llwb",
    "LWB_PREPAID": "llwb",
    "LWB_POSTPAID": "llwb",
    "LLWB": "llwb",
    "BWB": "bwb",
    "BWB_PREPAID": "bwb",
    "BWB_POSTPAID": "bwb",
    "NRWB": "nrwb",
    "NRWB_PREPAID": "nrwb",
    "NRWB_POSTPAID": "nrwb",
    "NRW": "nrwb",
    "DSTV": "dstv",
    "GOTV": "gotv",
    "STARTIMES": "startimes",
    "MRA": "mra",
    "MASM": "masm",
}

BILLERS_REQUIRING_AMOUNT = {"escom", "mra", "masm"}

# Water boards settle account bills (no redeemable prepaid token).
# Postpaid ESCOM is also a bill settlement, not a token purchase.
TOKENLESS_BILLERS = {"mra", "llwb", "bwb", "nrwb"}
POSTPAID_PROVIDER_SUFFIX = "_POSTPAID"
PREPAID_PROVIDER_SUFFIX = "_PREPAID"

# After checkout, funds land in collection_balance; bills/pay debits main_balance.
FULFILLMENT_RETRY_SECONDS = (0, 3, 8, 15, 30, 60, 90)


def bill_pay_reference(checkout_reference: str) -> str:
    """Unique reference for bills/pay (separate from checkout tx_ref)."""
    ref = (checkout_reference or "").strip()
    suffix = "-BP"
    max_len = 48
    if len(ref) + len(suffix) <= max_len:
        return f"{ref}{suffix}"
    return f"{ref[: max_len - len(suffix)]}{suffix}"

# PayChangu /bills/validate is often slow; use generous read timeout + retries.
PAYCHANGU_HTTP_TIMEOUT = httpx.Timeout(connect=20.0, read=90.0, write=20.0, pool=20.0)
VALIDATE_MAX_ATTEMPTS = 2

TOKEN_FIELD_KEYS = (
    "token",
    "voucher",
    "pin",
    "meter_token",
    "prepaid_token",
    "confirmation_code",
    "recharge_token",
    "utility_token",
)

UNITS_FIELD_KEYS = ("units", "kwh", "token_units", "amount_units", "energy", "unit")

# PayChangu ESCOM receipt object uses "Token" (see GET /bills/getTransactions/{ref})
RECEIPT_TOKEN_KEYS = ("Token", "token", "TOKEN", "Prepaid Token", "PrepaidToken")

# PayChangu /bills/validate — account holder name field variants
VALIDATE_NAME_KEYS = (
    "customer_name",
    "customerName",
    "account_name",
    "account_holder",
    "account_holder_name",
    "holder_name",
    "meter_holder",
    "meter_holder_name",
    "registered_name",
    "registered_customer",
    "name",
    "full_name",
    "subscriber_name",
    "meter_owner",
    "beneficiary_name",
    "client_name",
    "customer",
    # ESCOM validate returns registered name in `details`
    "details",
)

# Labels PayChangu/ESCOM embed before the holder name in free-text `details`.
_DETAILS_NAME_PATTERNS = (
    re.compile(
        r"(?i)(?:customer(?:\s*name)?|account(?:\s*holder)?|meter(?:\s*holder)?|"
        r"registered(?:\s*(?:to|name))?|subscriber|holder|name)\s*[:\-]\s*"
        r"([A-Za-z][A-Za-z\s,'.\-]{2,100}?)(?:\s*(?:\||/|\n|$|meter|account|no\.?|#))",
    ),
    re.compile(
        r"(?i)^\s*([A-Za-z][A-Za-z\s,'.\-]{2,80})\s*$",
    ),
)


def provider_to_biller(provider_code: str) -> str:
    code = (provider_code or "").upper()
    if code in PROVIDER_TO_BILLER:
        return PROVIDER_TO_BILLER[code]
    # ESCOM_POSTPAID / LWB_PREPAID → strip billing-mode suffix
    for suffix in (POSTPAID_PROVIDER_SUFFIX, PREPAID_PROVIDER_SUFFIX):
        if code.endswith(suffix):
            base = code[: -len(suffix)]
            if base in PROVIDER_TO_BILLER:
                return PROVIDER_TO_BILLER[base]
            return base.lower()
    return code.lower()


def provider_billing_mode(provider_code: str, provider: Optional[dict] = None) -> str:
    """Return 'prepaid' or 'postpaid' for a provider code / document."""
    if provider and provider.get("billing_mode") in ("prepaid", "postpaid"):
        return provider["billing_mode"]
    code = (provider_code or "").upper()
    if code.endswith(POSTPAID_PROVIDER_SUFFIX):
        return "postpaid"
    if code.endswith(PREPAID_PROVIDER_SUFFIX):
        return "prepaid"
    # Legacy water board codes are postpaid account bills.
    if code in {"LWB", "LLWB", "BWB", "NRWB", "NRW"}:
        return "postpaid"
    if code == "ESCOM":
        return "prepaid"
    return "prepaid"


# MRA duty payments can be identified either by a Payment Registration Number
# (PRN, generated per-bill on the MRA msmpay portal) or by the taxpayer's TPIN
# (Taxpayer Identification Number, a standing account identifier).
MRA_ACCOUNT_TYPES = {"PRN", "TPIN"}


def normalize_account_type(provider_code: str, account_type: Optional[str]) -> Optional[str]:
    """Normalize/validate the account identifier type for a provider.

    Only MRA currently supports multiple identifier types (PRN or TPIN).
    Unknown/blank values fall back to PRN for MRA (the historical default)
    and are ignored for every other biller.
    """
    biller = provider_to_biller(provider_code)
    if biller != "mra":
        return None
    normalized = (account_type or "").strip().upper()
    if normalized not in MRA_ACCOUNT_TYPES:
        return "PRN"
    return normalized


def biller_issues_token(provider_code: str) -> bool:
    """Whether PayChangu is expected to return a redeemable token for this biller."""
    code = (provider_code or "").upper()
    if provider_billing_mode(code) == "postpaid":
        return False
    biller = provider_to_biller(code)
    # Explicit prepaid water: prefer a token when the provider returns one,
    # but do not fail fulfillment if PayChangu only confirms the bill.
    if code.endswith(PREPAID_PROVIDER_SUFFIX) and biller in {"llwb", "bwb", "nrwb"}:
        return False
    if biller in TOKENLESS_BILLERS:
        return False
    return True


def _dig(obj: Any, *keys: str) -> Any:
    if not isinstance(obj, dict):
        return None
    for key in keys:
        if key in obj and obj[key] not in (None, ""):
            return obj[key]
    return None


def _walk_dicts(node: Any, depth: int = 0) -> list[dict]:
    found: list[dict] = []
    if depth > 6:
        return found
    if isinstance(node, dict):
        found.append(node)
        for value in node.values():
            found.extend(_walk_dicts(value, depth + 1))
    elif isinstance(node, list):
        for item in node[:20]:
            found.extend(_walk_dicts(item, depth + 1))
    return found


def _looks_like_person_name(text: str) -> bool:
    cleaned = text.strip()
    if not cleaned or len(cleaned) > 120:
        return False
    lowered = cleaned.lower()
    if lowered in ("null", "none", "n/a", "valid", "success", "true", "false"):
        return False
    if any(ch.isdigit() for ch in cleaned):
        return False
    if not re.search(r"[A-Za-z]{2,}", cleaned):
        return False
    blocked = ("meter", "account", "prepaid", "postpaid", "units", "balance", "verified")
    return not any(word in lowered for word in blocked)


def _extract_name_from_details_text(text: str) -> Optional[str]:
    raw = (text or "").strip()
    if not raw:
        return None
    for pattern in _DETAILS_NAME_PATTERNS:
        match = pattern.search(raw)
        if match:
            candidate = match.group(1).strip(" ,.'\"")
            if _looks_like_person_name(candidate):
                return candidate
    if _looks_like_person_name(raw):
        return raw
    return None


def _normalize_person_name(value: Any) -> Optional[str]:
    if value is None:
        return None
    if isinstance(value, dict):
        for key in VALIDATE_NAME_KEYS:
            nested = value.get(key)
            if nested is not None and str(nested).strip():
                normalized = _normalize_person_name(nested)
                if normalized:
                    return normalized
        return None
    text = str(value).strip()
    if not text or text.lower() in ("null", "none", "n/a"):
        return None
    extracted = _extract_name_from_details_text(text)
    if extracted:
        return extracted
    if _looks_like_person_name(text):
        return text
    return None


def parse_validate_bill_response(body: dict) -> dict:
    """Extract account holder name and validation payload from PayChangu validate response."""
    if not body:
        return {"customer_name": None, "raw": {}}

    layers: list[dict] = [body]
    data = body.get("data")
    if isinstance(data, dict):
        layers.append(data)
        inner = data.get("data")
        if isinstance(inner, dict):
            layers.append(inner)

    customer_name = None
    for layer in layers:
        for key in VALIDATE_NAME_KEYS:
            val = _dig(layer, key)
            customer_name = _normalize_person_name(val)
            if customer_name:
                break
        if customer_name:
            break

    if not customer_name:
        for block in _walk_dicts(body):
            for key in VALIDATE_NAME_KEYS:
                val = block.get(key)
                customer_name = _normalize_person_name(val)
                if customer_name:
                    break
            if customer_name:
                break

    raw_data = body.get("data") if isinstance(body.get("data"), dict) else body
    return {"customer_name": customer_name, "raw": raw_data}


def _parse_escom_token_string(raw: str) -> tuple[Optional[str], Optional[float]]:
    """
    Parse PayChangu ESCOM receipt text, e.g.
    '4367 9123 1211 2710 4930 . Units: 7.0'
    """
    text = (raw or "").strip()
    if not text:
        return None, None

    token_units = None
    units_match = re.search(r"units?\s*:\s*([\d.]+)", text, re.I)
    if units_match:
        try:
            token_units = float(units_match.group(1))
        except (TypeError, ValueError):
            pass
        text = text[: units_match.start()].strip()

    text = re.sub(r"[.\s]+$", "", text)
    digits = re.sub(r"\D", "", text)
    if len(digits) >= 16:
        return digits, token_units
    compact = re.sub(r"\s+", "", text)
    return (compact or None), token_units


def _extract_token_from_receipt(receipt: Any) -> tuple[Optional[str], Optional[float]]:
    if not isinstance(receipt, dict):
        return None, None
    for key in RECEIPT_TOKEN_KEYS:
        val = receipt.get(key)
        if val is not None and str(val).strip():
            return _parse_escom_token_string(str(val))
    return None, None


def parse_bill_pay_response(body: dict) -> dict:
    """Extract token/units from PayChangu POST /bills/pay or getTransactions response."""
    if not body:
        return {"success": False, "message": "Empty bill pay response"}

    layers = [body]
    if isinstance(body.get("data"), dict):
        layers.append(body["data"])
    if isinstance(body.get("data"), dict) and isinstance(body["data"].get("data"), dict):
        layers.append(body["data"]["data"])

    token = None
    token_units = None

    for layer in layers:
        receipt = layer.get("receipt")
        receipt_token, receipt_units = _extract_token_from_receipt(receipt)
        if receipt_token:
            token = receipt_token
            token_units = receipt_units
            break

    for layer in layers:
        if token:
            break
        for key in TOKEN_FIELD_KEYS:
            val = _dig(layer, key)
            if val is not None:
                parsed_token, parsed_units = _parse_escom_token_string(str(val))
                token = parsed_token or str(val).strip()
                if parsed_units is not None:
                    token_units = parsed_units
                break
        for key in UNITS_FIELD_KEYS:
            val = _dig(layer, key)
            if val is not None:
                try:
                    token_units = float(val)
                except (TypeError, ValueError):
                    pass
                break

    if not token:
        for block in _walk_dicts(body):
            receipt_token, receipt_units = _extract_token_from_receipt(block.get("receipt"))
            if receipt_token:
                token = receipt_token
                token_units = receipt_units
                break
            for key in TOKEN_FIELD_KEYS + RECEIPT_TOKEN_KEYS:
                val = block.get(key)
                if val is not None:
                    parsed_token, parsed_units = _parse_escom_token_string(str(val))
                    token = parsed_token or str(val).strip()
                    if parsed_units is not None:
                        token_units = parsed_units
                    break
            if token:
                break

    data_layer = body.get("data") if isinstance(body.get("data"), dict) else {}
    tx_status = str(
        data_layer.get("status") or body.get("status") or ""
    ).lower()
    status = str(body.get("status", "")).lower()
    success = bool(
        body.get("success") is True
        or status in ("success", "successful", "completed", "paid", "approved")
        or tx_status in ("success", "successful", "completed", "paid", "approved")
        or (body.get("status_code") in (200, 201) and token)
    )
    if not success and token:
        success = True

    message = body.get("message") or _dig(body.get("data", {}), "message") or ""
    return {
        "success": success,
        "token": token,
        "token_units": token_units,
        "message": message,
        "raw": body,
    }


async def get_bill_transaction_details(reference: str) -> dict:
    """
    Fetch bill payment by reference (PayChangu GET /bills/getTransactions/{reference}).
    Use when bills/pay succeeded but the immediate response omitted the token.
    """
    ref = (reference or "").strip()
    if not is_paychangu_configured():
        return {"success": False, "message": "PayChangu is not configured"}
    if not ref:
        return {"success": False, "message": "Reference is required"}

    try:
        async with httpx.AsyncClient(timeout=30.0) as client:
            response = await client.get(
                f"{PAYCHANGU_BASE_URL}/bills/getTransactions/{ref}",
                headers=_auth_headers(),
            )
        body = response.json() if response.content else {}
        if response.status_code == 404:
            return {
                "success": False,
                "message": body.get("message", "Bill transaction not found"),
                "http_status": 404,
            }
        if response.status_code != 200:
            return {
                "success": False,
                "message": body.get("message", "Could not fetch bill transaction"),
                "http_status": response.status_code,
                "raw": body,
            }

        parsed = parse_bill_pay_response(body)
        data = body.get("data") if isinstance(body.get("data"), dict) else {}
        return {
            # Tax/duty billers (e.g. MRA) confirm success without ever returning
            # a token, so fall back to the parsed status when there's no token.
            "success": bool(parsed.get("token")) or bool(parsed.get("success")),
            "token": parsed.get("token"),
            "token_units": parsed.get("token_units"),
            "message": parsed.get("message") or "Bill transaction retrieved",
            "paychangu_status": data.get("status"),
            "reference": data.get("reference") or ref,
            "raw": body,
        }
    except httpx.TimeoutException:
        return {"success": False, "message": "PayChangu bill transaction lookup timeout"}
    except Exception as e:
        logger.error("PayChangu getTransactions error for %s: %s", ref, e)
        return {"success": False, "message": "Bill transaction lookup unavailable"}


def _auth_headers() -> dict:
    return {
        "Authorization": f"Bearer {PAYCHANGU_SECRET_KEY}",
        "Content-Type": "application/json",
        "Accept": "application/json",
    }


# ============== MOBILE MONEY DIRECT CHARGE ==============
# In-app charge (no checkout redirect): customer approves an Airtel Money /
# TNM Mpamba prompt on their phone, we get a webhook / verify the charge, then
# bills/pay issues the token immediately — fastest path from payment to token.

_OPERATORS_CACHE: dict = {"fetched_at": 0.0, "operators": []}
_OPERATORS_CACHE_TTL_SECONDS = 12 * 3600


async def get_mobile_money_operators(force_refresh: bool = False) -> dict:
    """Supported direct-charge operators (GET /mobile-money), cached."""
    if not is_paychangu_configured():
        return {"success": False, "operators": [], "message": "PayChangu is not configured"}

    now = time.monotonic()
    if (
        not force_refresh
        and _OPERATORS_CACHE["operators"]
        and now - _OPERATORS_CACHE["fetched_at"] < _OPERATORS_CACHE_TTL_SECONDS
    ):
        return {"success": True, "operators": _OPERATORS_CACHE["operators"], "cached": True}

    try:
        async with httpx.AsyncClient(timeout=20.0) as client:
            response = await client.get(
                f"{PAYCHANGU_BASE_URL}/mobile-money",
                headers=_auth_headers(),
            )
        body = response.json() if response.content else {}
        if response.status_code != 200:
            return {
                "success": False,
                "operators": _OPERATORS_CACHE["operators"],
                "message": body.get("message", "Could not fetch mobile money operators"),
            }
        raw = body.get("data") or []
        operators = []
        for item in raw:
            if not isinstance(item, dict):
                continue
            operators.append({
                "ref_id": item.get("ref_id"),
                "name": item.get("name"),
                "short_code": item.get("short_code"),
            })
        if operators:
            _OPERATORS_CACHE["operators"] = operators
            _OPERATORS_CACHE["fetched_at"] = now
        return {"success": True, "operators": operators}
    except Exception as e:
        logger.error("PayChangu mobile-money operators error: %s", e)
        return {
            "success": False,
            "operators": _OPERATORS_CACHE["operators"],
            "message": "Mobile money operators unavailable",
        }


async def initiate_direct_charge(
    *,
    mobile: str,
    operator_ref_id: str,
    amount: float,
    charge_id: str,
    email: Optional[str] = None,
    first_name: Optional[str] = None,
    last_name: Optional[str] = None,
) -> dict:
    """
    Charge a customer's mobile money wallet in-app (no redirect).
    POST /mobile-money/payments/initialize — customer approves on their phone.
    """
    if not is_paychangu_configured():
        return {"success": False, "message": "PayChangu is not configured"}

    payload: dict[str, Any] = {
        "mobile": mobile.strip(),
        "mobile_money_operator_ref_id": operator_ref_id,
        "amount": str(int(amount)),
        "charge_id": charge_id,
    }
    if email:
        payload["email"] = email
    if first_name:
        payload["first_name"] = first_name
    if last_name:
        payload["last_name"] = last_name

    try:
        call_started = time.perf_counter()
        async with httpx.AsyncClient(timeout=30.0) as client:
            response = await client.post(
                f"{PAYCHANGU_BASE_URL}/mobile-money/payments/initialize",
                json=payload,
                headers=_auth_headers(),
            )
        logger.info(
            "PayChangu direct charge call time %.0fms (status %s) for %s",
            (time.perf_counter() - call_started) * 1000,
            response.status_code,
            charge_id,
        )
        body = response.json() if response.content else {}
        data = body.get("data") if isinstance(body.get("data"), dict) else {}
        api_status = str(body.get("status", "")).lower()
        if response.status_code in (200, 201) and api_status == "success":
            return {
                "success": True,
                "charge_id": data.get("charge_id") or charge_id,
                "charge_status": str(data.get("status", "pending")).lower(),
                "ref_id": data.get("ref_id"),
                "operator": (data.get("mobile_money") or {}).get("name"),
                "message": body.get("message", "Payment initiated — approve on your phone"),
                "raw": body,
            }
        logger.warning(
            "PayChangu direct charge %s returned %s: %s",
            charge_id,
            response.status_code,
            str(body)[:300],
        )
        return {
            "success": False,
            "message": body.get("message", "Mobile money charge failed to start"),
            "http_status": response.status_code,
            "raw": body,
        }
    except httpx.TimeoutException:
        return {"success": False, "message": "Mobile money charge timed out — try again"}
    except Exception as e:
        logger.error("PayChangu direct charge error for %s: %s", charge_id, e)
        return {"success": False, "message": "Mobile money charge service unavailable"}


async def initiate_hosted_checkout(
    *,
    amount: int,
    tx_ref: str,
    email: str,
    first_name: str,
    last_name: str,
    callback_url: str,
    return_url: str,
    title: str,
    description: str,
    meta: Optional[dict[str, Any]] = None,
) -> dict:
    """Create a PayChangu hosted checkout and return the payment URL."""
    if not is_paychangu_configured():
        return {"success": False, "message": "PayChangu is not configured"}

    payload: dict[str, Any] = {
        "amount": str(int(amount)),
        "currency": "MWK",
        "email": email,
        "first_name": first_name or "Customer",
        "last_name": last_name or "User",
        "callback_url": callback_url,
        "return_url": return_url,
        "tx_ref": tx_ref,
        "customization": {
            "title": title,
            "description": description,
        },
        "meta": meta or {},
    }
    try:
        async with httpx.AsyncClient(timeout=30.0) as client:
            response = await client.post(
                f"{PAYCHANGU_BASE_URL}/payment",
                json=payload,
                headers=_auth_headers(),
            )
        body = response.json() if response.content else {}
        if response.status_code in (200, 201):
            data = body.get("data") if isinstance(body.get("data"), dict) else {}
            payment_url = data.get("checkout_url") or data.get("link") or body.get("link")
            if payment_url:
                return {
                    "success": True,
                    "payment_url": payment_url,
                    "reference": tx_ref,
                    "raw": body,
                }
            return {"success": False, "message": "No payment URL received", "raw": body}
        logger.warning(
            "PayChangu checkout %s returned %s: %s",
            tx_ref,
            response.status_code,
            str(body)[:300],
        )
        return {
            "success": False,
            "message": body.get("message", "Payment initiation failed"),
            "http_status": response.status_code,
            "raw": body,
        }
    except httpx.TimeoutException:
        return {"success": False, "message": "Payment service timeout"}
    except Exception as e:
        logger.error("PayChangu checkout error for %s: %s", tx_ref, e)
        return {"success": False, "message": "Payment service unavailable"}


async def verify_direct_charge(charge_id: str) -> dict:
    """
    Check direct charge status (GET /mobile-money/payments/{charge_id}/verify).
    data.status: pending → success / failed.
    """
    if not is_paychangu_configured():
        return {"success": False, "message": "PayChangu is not configured"}

    ref = (charge_id or "").strip()
    if not ref:
        return {"success": False, "message": "Missing charge id"}

    try:
        async with httpx.AsyncClient(timeout=30.0) as client:
            response = await client.get(
                f"{PAYCHANGU_BASE_URL}/mobile-money/payments/{ref}/verify",
                headers=_auth_headers(),
            )
        body = response.json() if response.content else {}
        if response.status_code != 200:
            return {
                "success": False,
                "message": body.get("message", "Charge verification failed"),
                "http_status": response.status_code,
                "raw": body,
            }
        data = body.get("data") if isinstance(body.get("data"), dict) else {}
        charge_status = str(
            data.get("status") or body.get("status") or "pending"
        ).lower()
        return {
            "success": True,
            "charge_id": data.get("charge_id") or ref,
            "paychangu_status": charge_status,
            "raw": body,
        }
    except httpx.TimeoutException:
        return {"success": False, "message": "Charge verification timeout"}
    except Exception as e:
        logger.error("PayChangu verify direct charge error for %s: %s", ref, e)
        return {"success": False, "message": "Charge verification unavailable"}


# ============== BANK TRANSFER DIRECT CHARGE ==============
# Generates a unique bank account for instant transfer (MWK only).
# Customer transfers from their bank app; webhook / verify confirms payment.
# Supports MRA tax payments and all other billers once payment clears.


def _parse_bank_transfer_init_response(body: dict, charge_total: int) -> dict:
    data = body.get("data") if isinstance(body.get("data"), dict) else {}
    details = data.get("payment_account_details") if isinstance(
        data.get("payment_account_details"), dict
    ) else {}
    tx = data.get("transaction") if isinstance(data.get("transaction"), dict) else {}
    expires_at = None
    expires_ts = details.get("account_expiration_timestamp")
    if expires_ts is not None:
        try:
            expires_at = datetime.fromtimestamp(int(expires_ts), tz=timezone.utc).isoformat()
        except (TypeError, ValueError, OSError):
            pass
    amount = tx.get("amount") or data.get("amount") or charge_total
    return {
        "bank_name": details.get("bank_name"),
        "account_number": str(details.get("account_number") or "").strip(),
        "account_name": details.get("account_name"),
        "amount": int(float(amount)) if amount is not None else charge_total,
        "expires_at": expires_at,
        "charge_status": str(tx.get("status") or "pending").lower(),
    }


async def initiate_bank_transfer_charge(
    *,
    amount: float,
    charge_id: str,
    currency: str = "MWK",
) -> dict:
    """
    Create unique bank account details for direct bank transfer.
    POST /direct-charge/payments/initialize
    """
    if not is_paychangu_configured():
        return {"success": False, "message": "PayChangu is not configured"}

    payload = {
        "payment_method": "mobile_bank_transfer",
        "amount": str(int(amount)),
        "currency": currency,
        "charge_id": charge_id,
        "create_permanent_account": "false",
    }

    try:
        call_started = time.perf_counter()
        async with httpx.AsyncClient(timeout=30.0) as client:
            response = await client.post(
                f"{PAYCHANGU_BASE_URL}/direct-charge/payments/initialize",
                json=payload,
                headers=_auth_headers(),
            )
        logger.info(
            "PayChangu bank transfer charge call time %.0fms (status %s) for %s",
            (time.perf_counter() - call_started) * 1000,
            response.status_code,
            charge_id,
        )
        body = response.json() if response.content else {}
        api_status = str(body.get("status", "")).lower()
        if response.status_code in (200, 201) and api_status == "success":
            charge_total = int(amount)
            bank = _parse_bank_transfer_init_response(body, charge_total)
            if not bank.get("account_number"):
                return {
                    "success": False,
                    "message": "Bank account details were not returned by PayChangu",
                    "raw": body,
                }
            return {
                "success": True,
                "charge_id": charge_id,
                "charge_status": bank.get("charge_status", "pending"),
                "bank_account": bank,
                "message": (
                    f"Transfer exactly MWK {bank['amount']:,.0f} to the account below "
                    "using Instant Transfer in your bank app."
                ),
                "raw": body,
            }
        logger.warning(
            "PayChangu bank transfer %s returned %s: %s",
            charge_id,
            response.status_code,
            str(body)[:300],
        )
        return {
            "success": False,
            "message": body.get("message", "Bank transfer charge failed to start"),
            "http_status": response.status_code,
            "raw": body,
        }
    except httpx.TimeoutException:
        return {"success": False, "message": "Bank transfer setup timed out — try again"}
    except Exception as e:
        logger.error("PayChangu bank transfer error for %s: %s", charge_id, e)
        return {"success": False, "message": "Bank transfer service unavailable"}


async def verify_bank_transfer_charge(charge_id: str) -> dict:
    """GET /direct-charge/transactions/{charge_id}/details"""
    if not is_paychangu_configured():
        return {"success": False, "message": "PayChangu is not configured"}

    ref = (charge_id or "").strip()
    if not ref:
        return {"success": False, "message": "Missing charge id"}

    try:
        async with httpx.AsyncClient(timeout=30.0) as client:
            response = await client.get(
                f"{PAYCHANGU_BASE_URL}/direct-charge/transactions/{ref}/details",
                headers=_auth_headers(),
            )
        body = response.json() if response.content else {}
        if response.status_code != 200:
            return {
                "success": False,
                "message": body.get("message", "Bank transfer verification failed"),
                "http_status": response.status_code,
                "raw": body,
            }
        data = body.get("data") if isinstance(body.get("data"), dict) else {}
        tx = data.get("transaction") if isinstance(data.get("transaction"), dict) else data
        charge_status = str(
            tx.get("status") or data.get("status") or body.get("status") or "pending"
        ).lower()
        return {
            "success": True,
            "charge_id": tx.get("charge_id") or ref,
            "paychangu_status": charge_status,
            "raw": body,
        }
    except httpx.TimeoutException:
        return {"success": False, "message": "Bank transfer verification timeout"}
    except Exception as e:
        logger.error("PayChangu verify bank transfer error for %s: %s", ref, e)
        return {"success": False, "message": "Bank transfer verification unavailable"}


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
        async with httpx.AsyncClient(timeout=PAYCHANGU_HTTP_TIMEOUT) as client:
            response = await client.get(
                f"{PAYCHANGU_BASE_URL}/bills/getBillers",
                headers=_auth_headers(),
            )
        if response.status_code == 200:
            data = response.json()
            payload = data.get("data") if isinstance(data.get("data"), (dict, list)) else data
            if isinstance(payload, dict):
                raw = payload.get("billers") or payload.get("data") or []
            else:
                raw = payload if isinstance(payload, list) else data.get("billers") or []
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
    account_type = normalize_account_type(biller, account_type)

    if not account:
        return {"success": False, "valid": False, "message": "Account number is required"}

    if DEMO_MODE or not is_paychangu_configured():
        valid = len(account) >= 6
        return {
            "success": True,
            "valid": valid,
            "message": "Validated (demo/local)" if valid else "Invalid account format",
            "demo_mode": True,
            "customer_name": "Demo Account Holder" if valid else None,
            "data": {
                "account": account,
                "biller_id": biller,
                "customer_name": "Demo Account Holder" if valid else None,
            },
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

    last_error = "PayChangu validation failed"
    for attempt in range(1, VALIDATE_MAX_ATTEMPTS + 1):
        try:
            async with httpx.AsyncClient(timeout=PAYCHANGU_HTTP_TIMEOUT) as client:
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
                parsed = parse_validate_bill_response(body)
                data = parsed.get("raw") if isinstance(parsed.get("raw"), dict) else {}
                if not isinstance(data, dict):
                    data = body.get("data", body) if isinstance(body.get("data"), dict) else {}
                customer_name = parsed.get("customer_name")
                if customer_name and isinstance(data, dict):
                    data = {**data, "customer_name": customer_name}
                return {
                    "success": True,
                    "valid": bool(valid),
                    "message": body.get("message", "Validation complete"),
                    "customer_name": customer_name,
                    "data": data,
                }
            last_error = body.get("message", "Validation failed")
            logger.warning(
                "PayChangu validate attempt %s/%s HTTP %s: %s",
                attempt,
                VALIDATE_MAX_ATTEMPTS,
                response.status_code,
                str(body)[:300],
            )
        except httpx.TimeoutException:
            last_error = "PayChangu validation timeout"
            logger.warning(
                "PayChangu validate timeout attempt %s/%s biller=%s",
                attempt,
                VALIDATE_MAX_ATTEMPTS,
                biller,
            )
            if attempt < VALIDATE_MAX_ATTEMPTS:
                await asyncio.sleep(2)
                continue
        except httpx.RequestError as e:
            last_error = "Cannot reach PayChangu validation service"
            logger.error("PayChangu validate request error: %s", e)
            if attempt < VALIDATE_MAX_ATTEMPTS:
                await asyncio.sleep(2)
                continue
        except Exception as e:
            logger.error("PayChangu validate error: %s", e)
            return {"success": False, "valid": False, "message": "Validation service unavailable"}

    # PayChangu validate API is frequently slow/unreachable — allow checkout with a warning.
    if len(account) >= 6:
        logger.info(
            "PayChangu validate unavailable for %s; allowing degraded proceed for account %s",
            biller,
            account[:4] + "***",
        )
        degraded_msg = (
            "PayChangu validation timed out. You can continue — your duty reference will be "
            "verified when payment is processed."
            if biller == "mra"
            else "PayChangu validation timed out. You can continue — your meter will be "
            "verified when payment is processed."
        )
        return {
            "success": True,
            "valid": True,
            "validation_degraded": True,
            "message": degraded_msg,
            "data": {"account": account, "biller_id": biller},
        }

    return {"success": False, "valid": False, "message": last_error}


async def verify_payment_by_tx_ref(tx_ref: str) -> dict:
    """
    Confirm payment status with PayChangu when webhooks are delayed or return URL has no status.
    GET https://api.paychangu.com/verify-payment/{tx_ref}
    """
    if DEMO_MODE or not is_paychangu_configured():
        return {
            "success": False,
            "configured": False,
            "message": "PayChangu verification not available in demo mode",
        }

    ref = str(tx_ref).strip()
    if not ref:
        return {"success": False, "message": "Missing transaction reference"}

    try:
        async with httpx.AsyncClient(timeout=30.0) as client:
            response = await client.get(
                f"{PAYCHANGU_BASE_URL}/verify-payment/{ref}",
                headers=_auth_headers(),
            )
        body = response.json() if response.content else {}
        if response.status_code != 200:
            logger.warning(
                "PayChangu verify-payment %s returned %s: %s",
                ref,
                response.status_code,
                str(body)[:300],
            )
            return {
                "success": False,
                "message": body.get("message", "Verification request failed"),
                "http_status": response.status_code,
                "raw": body,
            }

        from utils.paychangu_webhook import extract_verify_payment_status

        verified_ref, paychangu_status = extract_verify_payment_status(body)
        return {
            "success": True,
            "tx_ref": verified_ref or ref,
            "paychangu_status": paychangu_status,
            "raw": body,
        }
    except httpx.TimeoutException:
        return {"success": False, "message": "PayChangu verification timeout"}
    except Exception as e:
        logger.error("PayChangu verify-payment error for %s: %s", ref, e)
        return {"success": False, "message": "Verification service unavailable"}


def _amount_from_balance(value: Any) -> float:
    try:
        return float(value or 0)
    except (TypeError, ValueError):
        return 0.0


async def get_wallet_balance(currency: str = "MWK") -> dict:
    """
    PayChangu wallet: collection_balance (checkout deposits) vs main_balance (bill pay / payouts).
    GET https://api.paychangu.com/wallet-balance?currency=MWK
    """
    if not is_paychangu_configured():
        return {"success": False, "message": "PayChangu is not configured"}

    try:
        async with httpx.AsyncClient(timeout=20.0) as client:
            response = await client.get(
                f"{PAYCHANGU_BASE_URL}/wallet-balance",
                params={"currency": currency},
                headers=_auth_headers(),
            )
        body = response.json() if response.content else {}
        if response.status_code != 200:
            return {
                "success": False,
                "message": body.get("message", "Could not read PayChangu wallet balance"),
                "http_status": response.status_code,
            }
        data = body.get("data") or body
        main_balance = _amount_from_balance(data.get("main_balance"))
        collection_balance = _amount_from_balance(data.get("collection_balance"))
        return {
            "success": True,
            "currency": data.get("currency", currency),
            "main_balance": main_balance,
            "collection_balance": collection_balance,
            "environment": data.get("environment"),
            "raw": body,
        }
    except httpx.TimeoutException:
        return {"success": False, "message": "PayChangu wallet balance timeout"}
    except Exception as e:
        logger.error("PayChangu wallet-balance error: %s", e)
        return {"success": False, "message": "Wallet balance service unavailable"}


_SETTLE_POLL_DELAYS_SECONDS = (0, 2, 5, 8, 15, 15)


def _collection_settle_endpoints() -> list[str]:
    paths: list[str] = []
    if PAYCHANGU_SETTLE_COLLECTION_PATH:
        paths.append(PAYCHANGU_SETTLE_COLLECTION_PATH)
    paths.extend([
        "/wallet-balance/withdraw-to-main-balance",
        "/wallet-balance/transfer-collection-to-main",
        "/wallet-balance/withdraw-to-main",
    ])
    seen: set[str] = set()
    ordered: list[str] = []
    for path in paths:
        normalized = (path or "").strip()
        if normalized and normalized not in seen:
            seen.add(normalized)
            ordered.append(normalized)
    return ordered


def _balances_moved_to_main(
    *,
    main_before: float,
    collection_before: float,
    main_after: float,
    collection_after: float,
    transfer_amount: float,
) -> bool:
    main_delta = main_after - main_before
    collection_delta = collection_before - collection_after
    threshold = max(1.0, transfer_amount * 0.95)
    return main_delta >= threshold or collection_delta >= threshold


async def settle_collection_to_main_balance(
    amount_mwk: Optional[float] = None,
    currency: str = "MWK",
    *,
    wait_for_balance_shift: bool = True,
) -> dict:
    """
    Move PayChangu collection_balance → main_balance so bills/pay can debit main.

    PayChangu does not document a public settlement API; we try configured/known
    paths and poll wallet-balance in case funds auto-settle asynchronously.
    """
    if DEMO_MODE or not is_paychangu_configured():
        return {"success": False, "message": "PayChangu settlement not available", "skipped": True}

    before = await get_wallet_balance(currency)
    if not before.get("success"):
        return before

    collection_before = float(before.get("collection_balance") or 0)
    main_before = float(before.get("main_balance") or 0)

    if collection_before <= 0:
        return {
            "success": True,
            "settled": False,
            "skipped": True,
            "message": "No collection balance to move",
            "main_balance": main_before,
            "collection_balance": collection_before,
        }

    transfer_amount = int(min(collection_before, float(amount_mwk)) if amount_mwk else collection_before)
    if transfer_amount <= 0:
        return {
            "success": True,
            "settled": False,
            "skipped": True,
            "message": "Nothing to transfer",
            "main_balance": main_before,
            "collection_balance": collection_before,
        }

    attempted: list[dict[str, Any]] = []
    settled_via_api = False
    api_message = ""
    # PayChangu has no documented collection→main API. Probe POST then GET;
    # most paths 404/405 quickly — avoid long waits when nothing works.
    api_available = False

    for path in _collection_settle_endpoints():
        payload = {
            "currency": currency,
            "amount": str(transfer_amount),
            "source": "collection",
            "destination": "main_balance",
            "transfer_type": "collection_to_main",
            "charge_id": f"PC-SETTLE-{uuid.uuid4().hex[:12].upper()}",
        }
        for method in ("POST", "GET"):
            try:
                async with httpx.AsyncClient(timeout=20.0) as client:
                    if method == "POST":
                        response = await client.post(
                            f"{PAYCHANGU_BASE_URL}{path}",
                            json=payload,
                            headers=_auth_headers(),
                        )
                    else:
                        response = await client.get(
                            f"{PAYCHANGU_BASE_URL}{path}",
                            params={
                                "currency": currency,
                                "amount": str(transfer_amount),
                            },
                            headers=_auth_headers(),
                        )
                body = response.json() if response.content else {}
                attempted.append({
                    "path": path,
                    "method": method,
                    "http_status": response.status_code,
                    "status": body.get("status"),
                })
                if response.status_code in (200, 201) and str(body.get("status", "")).lower() == "success":
                    settled_via_api = True
                    api_available = True
                    api_message = body.get("message") or "Collection moved to main balance"
                    break
                if response.status_code not in (404, 405):
                    api_available = True
                if body.get("message"):
                    api_message = str(body.get("message"))
            except Exception as exc:
                attempted.append({"path": path, "method": method, "error": str(exc)})
                logger.warning("PayChangu collection settle attempt %s %s failed: %s", method, path, exc)
        if settled_via_api:
            break

    # If every probe was 404/405, skip the long poll — funds can only move in the dashboard.
    delays = _SETTLE_POLL_DELAYS_SECONDS if (wait_for_balance_shift and (settled_via_api or api_available)) else (0,)
    for delay in delays:
        if delay:
            await asyncio.sleep(delay)
        after = await get_wallet_balance(currency)
        if not after.get("success"):
            continue
        main_after = float(after.get("main_balance") or 0)
        collection_after = float(after.get("collection_balance") or 0)
        if _balances_moved_to_main(
            main_before=main_before,
            collection_before=collection_before,
            main_after=main_after,
            collection_after=collection_after,
            transfer_amount=transfer_amount,
        ):
            logger.info(
                "PayChangu collection→main: moved ~MWK %s (main %s→%s, collection %s→%s)",
                transfer_amount,
                main_before,
                main_after,
                collection_before,
                collection_after,
            )
            return {
                "success": True,
                "settled": True,
                "method": "api" if settled_via_api else "balance_poll",
                "amount_mwk": transfer_amount,
                "main_balance_before": main_before,
                "main_balance_after": main_after,
                "collection_balance_before": collection_before,
                "collection_balance_after": collection_after,
                "message": api_message or f"Moved MWK {transfer_amount:,.0f} to main balance",
                "attempted_endpoints": attempted,
            }

    after = await get_wallet_balance(currency)
    main_after = float(after.get("main_balance") or main_before) if after.get("success") else main_before
    collection_after = float(after.get("collection_balance") or collection_before) if after.get("success") else collection_before

    return {
        "success": False,
        "settled": False,
        "manual_required": True,
        "amount_mwk": transfer_amount,
        "main_balance": main_after,
        "collection_balance": collection_after,
        "main_balance_before": main_before,
        "collection_balance_before": collection_before,
        "attempted_endpoints": attempted,
        "message": (
            f"MWK {collection_after:,.0f} still in PayChangu collection_balance. "
            "Transfer to main balance in PayChangu dashboard → Wallet "
            "(no public settlement API yet)."
        ),
        "dashboard_url": "https://dashboard.paychangu.com",
    }


async def ensure_collection_in_main_balance(
    required_main_mwk: float = 0,
    currency: str = "MWK",
) -> dict:
    """If collection holds real checkout funds, try to move them to main for bills/pay."""
    if not PAYCHANGU_AUTO_SETTLE_COLLECTION:
        return {"success": True, "skipped": True, "message": "Auto-settle disabled"}

    bal = await get_wallet_balance(currency)
    if not bal.get("success"):
        return bal

    main = float(bal.get("main_balance") or 0)
    collection = float(bal.get("collection_balance") or 0)
    required = max(0.0, float(required_main_mwk))

    if collection <= 0:
        return {
            "success": True,
            "skipped": True,
            "main_balance": main,
            "collection_balance": collection,
            "message": "No collection balance",
        }

    # Move all collection funds to main (not only when main is short).
    result = await settle_collection_to_main_balance(None, currency)
    result["main_balance"] = result.get("main_balance_after", result.get("main_balance", main))
    result["collection_balance"] = result.get(
        "collection_balance_after", result.get("collection_balance", collection)
    )
    result["required_main_mwk"] = required
    return result


async def check_bill_pay_funding(utility_amount_mwk: float) -> dict:
    """
    Checkout proceeds fund collection_balance; bills/pay uses main_balance only.
    Platform fee (4%) stays in PayChangu when we debit only utility_amount_mwk for ESCOM.
    """
    amount = float(utility_amount_mwk)
    bal = await get_wallet_balance()
    if not bal.get("success"):
        return {**bal, "ready": False, "retryable": True}

    main = bal["main_balance"]
    collection = bal["collection_balance"]

    if collection > 0 and main < amount and PAYCHANGU_AUTO_SETTLE_COLLECTION:
        settle = await ensure_collection_in_main_balance(amount)
        if settle.get("settled"):
            bal = await get_wallet_balance()
            if bal.get("success"):
                main = bal["main_balance"]
                collection = bal["collection_balance"]
    negative_main = main < 0
    revenue_note = (
        "Your 4% platform fee from checkout stays in your PayChangu wallet; "
        "only the utility amount is sent to the provider."
    )

    if main >= amount:
        return {
            "ready": True,
            "retryable": False,
            "negative_main": negative_main,
            "main_balance": main,
            "collection_balance": collection,
            "message": revenue_note,
        }

    if collection >= amount:
        settle_hint = (
            "Payment is confirmed in PayChangu but checkout funds are in collection_balance. "
            "Utility tokens need main_balance for bills/pay — check PayChangu dashboard wallet / "
            "Payouts & Settlements, or contact PayChangu support. Bank settlement (T+1/T+2) is separate. "
        )
        if negative_main:
            settle_hint = (
                f"Main balance is negative (MWK {main:,.0f}) while MWK {collection:,.0f} is in collection. "
                "Resolve wallet funding in the PayChangu dashboard before bill pay can run. "
            )
        return {
            "ready": False,
            "retryable": True,
            "settling": True,
            "negative_main": negative_main,
            "main_balance": main,
            "collection_balance": collection,
            "message": f"{settle_hint}{revenue_note}",
        }

    total = main + collection
    return {
        "ready": False,
        "retryable": True,
        "settling": collection > 0 and main < amount,
        "negative_main": negative_main,
        "main_balance": main,
        "collection_balance": collection,
        "message": (
            f"Need MWK {amount:,.0f} in main balance for utility token; "
            f"available MWK {total:,.0f} (main {main:,.0f} + collection {collection:,.0f}). "
            + (
                "Settle collection → main in PayChangu if checkout payments are stuck in collection. "
                if collection > 0
                else ""
            )
            + revenue_note
        ),
    }


async def pay_bill(
    *,
    provider_code: str,
    account_number: str,
    amount: Optional[float],
    reference: str,
    customer_name: Optional[str] = None,
    account_type: Optional[str] = None,
) -> dict:
    """
    Pay utility bill via PayChangu (debits PayChangu wallet balance).
    POST https://api.paychangu.com/bills/pay
    """
    if not is_paychangu_configured():
        return {
            "success": False,
            "message": "PayChangu is not configured",
            "configured": False,
        }

    biller = provider_to_biller(provider_code)
    account = (account_number or "").strip()
    ref = (reference or "").strip()
    issues_token = biller_issues_token(provider_code)

    if not account:
        return {"success": False, "message": "Account number is required"}
    if not ref:
        return {"success": False, "message": "Transaction reference is required"}
    if biller in BILLERS_REQUIRING_AMOUNT and amount is None:
        return {"success": False, "message": f"Amount is required for biller '{biller}'"}

    payload: dict[str, Any] = {
        "biller": biller,
        "account": account,
        "reference": ref,
    }
    if customer_name:
        payload["customer_name"] = customer_name
    if account_type:
        payload["account_type"] = account_type
    if amount is not None and biller in BILLERS_REQUIRING_AMOUNT:
        payload["amount"] = str(int(amount))
    elif amount is not None and biller not in ("dstv", "gotv", "startimes"):
        payload["amount"] = str(int(amount))

    try:
        call_started = time.perf_counter()
        async with httpx.AsyncClient(timeout=60.0) as client:
            response = await client.post(
                f"{PAYCHANGU_BASE_URL}/bills/pay",
                json=payload,
                headers=_auth_headers(),
            )
        logger.info(
            "PayChangu bills/pay call time %.0fms (status %s) for %s",
            (time.perf_counter() - call_started) * 1000,
            response.status_code,
            ref,
        )
        body = response.json() if response.content else {}
        parsed = parse_bill_pay_response(body)

        if response.status_code not in (200, 201):
            logger.warning(
                "PayChangu bills/pay %s returned %s: %s",
                ref,
                response.status_code,
                str(body)[:400],
            )
            return {
                "success": False,
                "message": parsed.get("message") or body.get("message", "Bill payment failed"),
                "http_status": response.status_code,
                "biller": biller,
                "raw": body,
            }

        if not parsed.get("success"):
            lookup = await get_bill_transaction_details(ref)
            if lookup.get("token"):
                parsed = {
                    "success": True,
                    "token": lookup["token"],
                    "token_units": lookup.get("token_units"),
                    "message": "Token recovered from PayChangu transaction record",
                }
            else:
                return {
                    "success": False,
                    "message": parsed.get("message") or "Bill payment was not confirmed",
                    "biller": biller,
                    "token": parsed.get("token"),
                    "raw": body,
                }

        if not parsed.get("token") and issues_token:
            lookup = await get_bill_transaction_details(ref)
            if lookup.get("token"):
                parsed["token"] = lookup["token"]
                parsed["token_units"] = lookup.get("token_units")
                parsed["success"] = True
            else:
                return {
                    "success": False,
                    "message": (
                        "Bill payment succeeded but no token was returned. "
                        "Check PayChangu dashboard or contact support."
                    ),
                    "biller": biller,
                    "raw": body,
                }
        elif not parsed.get("token") and not issues_token:
            # Tax/duty payment (e.g. MRA) — PayChangu confirms the payment itself;
            # there is no prepaid token to redeem, so success does not require one.
            logger.info("PayChangu bills/pay OK for %s biller=%s (no token expected)", ref, biller)

        logger.info("PayChangu bills/pay OK for %s biller=%s", ref, biller)
        return {
            "success": True,
            "token": parsed["token"],
            "token_units": parsed.get("token_units"),
            "message": parsed.get("message") or "Bill paid",
            "biller": biller,
            "raw": body,
        }
    except httpx.TimeoutException:
        return {"success": False, "message": "PayChangu bill payment timeout", "biller": biller}
    except Exception as e:
        logger.error("PayChangu bills/pay error for %s: %s", ref, e)
        return {"success": False, "message": "Bill payment service unavailable", "biller": biller}


async def fulfill_utility_purchase(
    *,
    provider_code: str,
    account_number: str,
    amount: float,
    reference: str,
    customer_name: Optional[str] = None,
    account_type: Optional[str] = None,
    wait_for_settlement: bool = True,
) -> dict:
    """
    Pay bill with PayChangu after checkout.

    Revenue model:
    - Customer pays utility_amount + 4% via checkout → collection_balance
    - bills/pay debits main_balance by utility_amount only → ESCOM token
    - The 4% fee remains in your PayChangu wallet (no separate pre-funding needed
      once checkout funds are available in main balance)
    """
    if DEMO_MODE:
        return {
            "success": False,
            "message": "Demo mode disabled for real tokens. Set DEMO_MODE=false and use live PayChangu keys.",
            "demo_mode": True,
        }

    if not is_paychangu_configured():
        return {
            "success": False,
            "message": "PayChangu secret key not configured",
        }

    utility_amount = float(amount)
    bill_ref = bill_pay_reference(reference)
    issues_token = biller_issues_token(provider_code)
    normalized_account_type = normalize_account_type(provider_code, account_type)

    for lookup_ref in (bill_ref, reference):
        existing = await get_bill_transaction_details(lookup_ref)
        if existing.get("token"):
            logger.info(
                "Recovered existing PayChangu bill token for %s via %s",
                reference,
                lookup_ref,
            )
            return {
                "success": True,
                "token": existing["token"],
                "token_units": existing.get("token_units"),
                "message": "Token recovered from PayChangu",
                "bill_pay_reference": lookup_ref,
                "recovered": True,
            }

    delays = FULFILLMENT_RETRY_SECONDS if wait_for_settlement else (0,)
    last_result: dict = {"success": False, "message": "Bill fulfillment not attempted"}

    for delay in delays:
        if delay:
            await asyncio.sleep(delay)

        if PAYCHANGU_AUTO_SETTLE_COLLECTION:
            await ensure_collection_in_main_balance(utility_amount)

        funding = await check_bill_pay_funding(utility_amount)
        wallet_snapshot = {
            "main_balance": funding.get("main_balance"),
            "collection_balance": funding.get("collection_balance"),
            "negative_main": funding.get("negative_main", False),
        }

        # Always call bills/pay after checkout — pre-check is advisory only.
        result = await pay_bill(
            provider_code=provider_code,
            account_number=account_number,
            amount=utility_amount,
            reference=bill_ref,
            customer_name=customer_name,
            account_type=normalized_account_type,
        )
        if result.get("success") and (result.get("token") or not issues_token):
            result["wallet"] = wallet_snapshot
            result["bill_pay_reference"] = bill_ref
            return result

        api_msg = result.get("message", "Bill payment failed")
        funding_msg = funding.get("message", "")
        if not funding.get("ready") and funding_msg:
            display_msg = funding_msg
            if api_msg and api_msg.lower() not in funding_msg.lower():
                display_msg = f"{funding_msg} ({api_msg})"
        else:
            display_msg = api_msg

        last_result = {
            **result,
            "retryable": True,
            "message": display_msg,
            "wallet": wallet_snapshot,
            "bill_pay_reference": bill_ref,
        }
        msg_lower = (api_msg or "").lower()
        settling = funding.get("settling", False) or any(
            x in msg_lower for x in ("insufficient", "balance", "fund")
        )
        last_result["settling"] = settling
        if settling and wait_for_settlement:
            continue
        if not funding.get("retryable", True):
            return last_result

    return last_result


def _extract_authorization_from_verify_body(body: dict) -> dict:
    if not isinstance(body, dict):
        return {}
    data = body.get("data") if isinstance(body.get("data"), dict) else body
    nested_tx = data.get("transaction") if isinstance(data.get("transaction"), dict) else {}
    auth = data.get("authorization") if isinstance(data.get("authorization"), dict) else {}
    if not auth and isinstance(nested_tx.get("authorization"), dict):
        auth = nested_tx["authorization"]
    return auth if isinstance(auth, dict) else {}


async def refund_card_charge(charge_id: str) -> dict:
    """POST /charge-card/refund/{charge_id}"""
    ref = (charge_id or "").strip()
    if not ref:
        return {"success": False, "message": "Missing card charge id"}
    if not is_paychangu_configured():
        return {"success": False, "message": "PayChangu is not configured"}

    try:
        async with httpx.AsyncClient(timeout=45.0) as client:
            response = await client.post(
                f"{PAYCHANGU_BASE_URL}/charge-card/refund/{ref}",
                headers=_auth_headers(),
            )
        body = response.json() if response.content else {}
        ok = response.status_code in (200, 201) and str(body.get("status", "")).lower() == "success"
        if ok:
            return {
                "success": True,
                "refund_channel": "card",
                "paychangu_refund_ref": ref,
                "message": body.get("message", "Card refund initiated"),
                "raw": body,
            }
        return {
            "success": False,
            "message": body.get("message", "Card refund failed"),
            "http_status": response.status_code,
            "raw": body,
        }
    except Exception as e:
        logger.error("PayChangu card refund error for %s: %s", ref, e)
        return {"success": False, "message": "Card refund service unavailable"}


async def initiate_mobile_money_payout(
    *,
    mobile: str,
    operator_ref_id: str,
    amount: float,
    charge_id: str,
    email: Optional[str] = None,
    first_name: Optional[str] = None,
    last_name: Optional[str] = None,
) -> dict:
    """POST /mobile-money/payouts/initialize — send funds back to the customer's MoMo wallet."""
    if not is_paychangu_configured():
        return {"success": False, "message": "PayChangu is not configured"}

    payload: dict[str, Any] = {
        "mobile": mobile.strip(),
        "mobile_money_operator_ref_id": operator_ref_id,
        "amount": str(int(amount)),
        "charge_id": charge_id,
    }
    if email:
        payload["email"] = email
    if first_name:
        payload["first_name"] = first_name
    if last_name:
        payload["last_name"] = last_name

    try:
        async with httpx.AsyncClient(timeout=45.0) as client:
            response = await client.post(
                f"{PAYCHANGU_BASE_URL}/mobile-money/payouts/initialize",
                json=payload,
                headers=_auth_headers(),
            )
        body = response.json() if response.content else {}
        data = body.get("data") if isinstance(body.get("data"), dict) else {}
        ok = response.status_code in (200, 201) and str(body.get("status", "")).lower() == "success"
        if ok:
            return {
                "success": True,
                "refund_channel": "mobile_money",
                "paychangu_refund_ref": data.get("charge_id") or charge_id,
                "message": body.get("message", "Refund sent to mobile money"),
                "raw": body,
            }
        return {
            "success": False,
            "message": body.get("message", "Mobile money refund failed"),
            "http_status": response.status_code,
            "raw": body,
        }
    except Exception as e:
        logger.error("PayChangu mobile money payout error for %s: %s", charge_id, e)
        return {"success": False, "message": "Mobile money refund service unavailable"}


async def resolve_payment_refund_target(tx: dict) -> dict:
    """
    Determine how to refund a paid transaction back to the original payment method.
    Returns {success, channel, mobile, operator_ref_id, charge_id, message}.
    """
    method = (tx.get("payment_method") or "paychangu_checkout").strip()
    reference = (tx.get("reference") or "").strip()

    if method == "wallet":
        return {"success": True, "channel": "wallet"}

    if method == "mobile_money_direct":
        from utils.field_encryption import decrypt_value

        mobile = decrypt_value(tx.get("momo_mobile")) or ""
        operator_ref = tx.get("momo_operator_ref_id")
        if not mobile or not operator_ref:
            return {
                "success": False,
                "message": "Mobile money payment details are missing — contact support",
            }
        return {
            "success": True,
            "channel": "mobile_money",
            "mobile": mobile,
            "operator_ref_id": operator_ref,
            "charge_id": reference,
        }

    if method == "bank_transfer_direct":
        verification = await verify_bank_transfer_charge(reference)
        if not verification.get("success"):
            return {
                "success": False,
                "message": verification.get("message", "Could not verify bank payment"),
            }
        raw = verification.get("raw") or {}
        auth = _extract_authorization_from_verify_body(raw)
        mobile = auth.get("mobile_number")
        if mobile and str(mobile).strip() not in ("0", ""):
            operators = await get_mobile_money_operators()
            operator_ref = None
            if operators.get("success"):
                for op in operators.get("operators") or []:
                    if op.get("ref_id"):
                        operator_ref = op["ref_id"]
                        break
            if operator_ref:
                return {
                    "success": True,
                    "channel": "mobile_money",
                    "mobile": str(mobile).strip(),
                    "operator_ref_id": operator_ref,
                    "charge_id": reference,
                }
        return {
            "success": False,
            "message": (
                "Bank transfer refunds are processed manually — contact support with "
                f"reference {reference}"
            ),
        }

    verification = await verify_payment_by_tx_ref(reference)
    if not verification.get("success"):
        return {
            "success": False,
            "message": verification.get("message", "Could not verify original payment"),
        }

    raw = verification.get("raw") or {}
    auth = _extract_authorization_from_verify_body(raw)
    channel = (auth.get("channel") or "").lower()
    charge_id = reference

    if "card" in channel:
        return {
            "success": True,
            "channel": "card",
            "charge_id": charge_id,
        }

    mobile = auth.get("mobile_number")
    if mobile and str(mobile).strip() not in ("0", ""):
        operators = await get_mobile_money_operators()
        operator_ref = None
        if operators.get("success"):
            for op in operators.get("operators") or []:
                if op.get("ref_id"):
                    operator_ref = op["ref_id"]
                    break
        if operator_ref:
            return {
                "success": True,
                "channel": "mobile_money",
                "mobile": str(mobile).strip(),
                "operator_ref_id": operator_ref,
                "charge_id": charge_id,
            }

    return {
        "success": False,
        "message": (
            "Could not determine the original payment method for a refund — "
            f"contact support with reference {reference}"
        ),
    }


async def refund_to_original_payment_method(
    tx: dict,
    *,
    amount: float,
    refund_ref: str,
    user: Optional[dict] = None,
) -> dict:
    """Execute a PayChangu refund/payout to the customer's original payment method."""
    target = await resolve_payment_refund_target(tx)
    if not target.get("success"):
        return target

    channel = target.get("channel")
    if channel == "wallet":
        return {"success": True, "channel": "wallet"}

    if channel == "card":
        return await refund_card_charge(target.get("charge_id") or refund_ref)

    if channel == "mobile_money":
        name_parts = ((user or {}).get("full_name") or "").split()
        return await initiate_mobile_money_payout(
            mobile=target["mobile"],
            operator_ref_id=target["operator_ref_id"],
            amount=amount,
            charge_id=refund_ref,
            email=(user or {}).get("email"),
            first_name=name_parts[0] if name_parts else None,
            last_name=name_parts[-1] if len(name_parts) > 1 else None,
        )

    return {"success": False, "message": "Unsupported refund channel"}
