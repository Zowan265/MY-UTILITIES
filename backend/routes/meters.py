"""
Meter analytics routes — purchase history, postpaid comparison, and rate tiers.
"""
from collections import defaultdict
from datetime import datetime, timezone, timedelta
from typing import Optional

from fastapi import APIRouter, HTTPException, Depends

from utils.database import db
from utils.auth import get_current_user
from utils.field_encryption import decrypt_value
from utils.transaction_crypto import decrypt_transactions_list
from utils.meter_monitoring import (
    UTILITY_RATES,
    UTILITY_PROVIDER_TYPES,
    calculate_postpaid_bill,
    get_utility_rates,
    plain_account_number,
    estimate_units,
)

router = APIRouter(prefix="/meters", tags=["Meters"])


def _month_key(iso_date: str) -> str:
    try:
        dt = datetime.fromisoformat(iso_date.replace("Z", "+00:00"))
        return dt.strftime("%b %Y")
    except (ValueError, TypeError):
        return "Unknown"


async def _user_utility_transactions(user_id: str):
    txs = await db.transactions.find(
        {"user_id": user_id, "status": "success"},
        {"_id": 0},
    ).sort("created_at", -1).to_list(2000)

    providers = await db.providers.find({}, {"_id": 0}).to_list(50)
    utility_codes = {
        p["code"]
        for p in providers
        if p.get("type") in UTILITY_PROVIDER_TYPES
    }

    result = []
    for tx in txs:
        if tx.get("provider_code") not in utility_codes:
            continue
        plain = dict(tx)
        plain["account_number"] = plain_account_number(tx.get("account_number", ""))
        if plain["account_number"]:
            result.append(plain)
    return result, {p["code"]: p for p in providers}


@router.get("/list")
async def list_user_meters(current_user: dict = Depends(get_current_user)):
    """List utility meters derived from purchase history and saved accounts."""
    txs, providers = await _user_utility_transactions(current_user["id"])
    saved = await db.saved_accounts.find(
        {"user_id": current_user["id"]},
        {"_id": 0},
    ).to_list(100)

    grouped: dict[str, dict] = {}

    def _ensure(account: str, provider_code: str, nickname: Optional[str] = None):
        key = f"{account}_{provider_code}"
        if key not in grouped:
            provider = providers.get(provider_code, {})
            unit = (
                get_utility_rates(provider_code) or {}
            ).get("unit") or ("kWh" if provider_code == "ESCOM" else "m³")
            grouped[key] = {
                "account_number": account,
                "provider_code": provider_code,
                "provider_name": provider.get("name", provider_code),
                "nickname": nickname,
                "total_spent": 0.0,
                "total_units": 0.0,
                "unit_label": unit,
                "transaction_count": 0,
                "last_purchase": None,
            }
        if nickname and not grouped[key].get("nickname"):
            grouped[key]["nickname"] = nickname

    for tx in txs:
        account = tx["account_number"]
        code = tx["provider_code"]
        _ensure(account, code)
        key = f"{account}_{code}"
        grouped[key]["total_spent"] += float(tx.get("amount") or 0)
        grouped[key]["total_units"] += estimate_units(
            float(tx.get("amount") or 0), tx.get("token_units")
        )
        grouped[key]["transaction_count"] += 1
        if not grouped[key]["last_purchase"] or tx["created_at"] > grouped[key]["last_purchase"]:
            grouped[key]["last_purchase"] = tx["created_at"]

    for account in saved:
        code = account.get("provider_code")
        provider_doc = providers.get(code)
        if not provider_doc:
            provider_doc = await db.providers.find_one({"code": code}, {"_id": 0})
        if not provider_doc or provider_doc.get("type") not in UTILITY_PROVIDER_TYPES:
            continue
        raw = account.get("account_number", "")
        plain = decrypt_value(raw) if raw else ""
        if plain and code:
            _ensure(plain, code, account.get("nickname"))

    meters = sorted(
        grouped.values(),
        key=lambda m: m.get("last_purchase") or "",
        reverse=True,
    )
    return {"meters": meters, "total": len(meters)}


@router.get("/rates/{provider_code}")
async def get_rates(provider_code: str):
    """Public utility rate tiers for comparison display."""
    rates = get_utility_rates(provider_code.upper())
    if not rates:
        raise HTTPException(status_code=404, detail="Rates not available for this provider")
    return rates


@router.get("/dashboard/{account_number}")
async def get_meter_dashboard(
    account_number: str,
    provider_code: Optional[str] = None,
    current_user: dict = Depends(get_current_user),
):
    """Detailed meter dashboard from purchase history and live monitoring balance."""
    txs, providers = await _user_utility_transactions(current_user["id"])
    meter_txs = [t for t in txs if t["account_number"] == account_number]
    if provider_code:
        meter_txs = [t for t in meter_txs if t["provider_code"] == provider_code.upper()]

    if not meter_txs:
        raise HTTPException(status_code=404, detail="No purchase history for this meter")

    provider_code = meter_txs[0]["provider_code"]
    provider = providers.get(provider_code) or await db.providers.find_one(
        {"code": provider_code}, {"_id": 0}
    )
    rates = get_utility_rates(provider_code) or {
        "tiers": [],
        "fixed_charge": 0,
        "tips": [],
        "unit": "kWh" if provider_code == "ESCOM" else "m³",
    }

    total_spent = sum(float(t.get("amount") or 0) for t in meter_txs)
    total_units = sum(
        estimate_units(float(t.get("amount") or 0), t.get("token_units"))
        for t in meter_txs
    )
    total_purchases = len(meter_txs)
    average_purchase = round(total_spent / total_purchases, 0) if total_purchases else 0

    monthly: dict[str, dict] = defaultdict(lambda: {"amount": 0.0, "units": 0.0, "purchases": 0})
    for tx in meter_txs:
        month = _month_key(tx.get("created_at", ""))
        monthly[month]["amount"] += float(tx.get("amount") or 0)
        monthly[month]["units"] += estimate_units(
            float(tx.get("amount") or 0), tx.get("token_units")
        )
        monthly[month]["purchases"] += 1

    monthly_history = [
        {"month": month, **data}
        for month, data in sorted(
            monthly.items(),
            key=lambda x: datetime.strptime(x[0], "%b %Y") if x[0] != "Unknown" else datetime.min,
        )
    ]

    if len(monthly_history) >= 2:
        recent = monthly_history[-1]["amount"]
        prior = monthly_history[-2]["amount"]
        if prior > 0:
            pct = round(((recent - prior) / prior) * 100, 1)
            direction = "up" if pct > 5 else "down" if pct < -5 else "stable"
        else:
            pct, direction = 0, "stable"
    else:
        pct, direction = 0, "stable"

    recent_months = monthly_history[-3:] if monthly_history else []
    avg_monthly_spend = (
        sum(m["amount"] for m in recent_months) / len(recent_months)
        if recent_months
        else average_purchase
    )
    avg_monthly_units = (
        sum(m["units"] for m in recent_months) / len(recent_months)
        if recent_months
        else (total_units / max(1, len(monthly_history)))
    )

    estimated_postpaid = calculate_postpaid_bill(avg_monthly_units, provider_code)
    prepaid_avg = round(avg_monthly_spend, 0)
    savings = max(0, round(estimated_postpaid - prepaid_avg, 0))

    latest_reading = await db.meter_readings.find_one(
        {
            "user_id": current_user["id"],
            "meter_number": account_number,
            "provider_code": provider_code,
        },
        sort=[("reading_date", -1)],
    )

    saved = await db.saved_accounts.find_one(
        {
            "user_id": current_user["id"],
            "provider_code": provider_code,
        },
        {"_id": 0},
    )
    nickname = None
    if saved:
        saved_plain = decrypt_value(saved.get("account_number", ""))
        if saved_plain == account_number:
            nickname = saved.get("nickname")

    return {
        "meter": {
            "account_number": account_number,
            "provider_code": provider_code,
            "provider_name": (provider or {}).get("name", provider_code),
            "nickname": nickname,
            "balance_units": (latest_reading or {}).get("balance_units"),
            "last_recharge_date": (latest_reading or {}).get("last_recharge_date"),
        },
        "summary": {
            "total_spent": round(total_spent, 0),
            "total_units": round(total_units, 1),
            "total_purchases": total_purchases,
            "average_purchase": average_purchase,
            "unit_label": rates.get("unit", "units"),
        },
        "trend": {
            "percentage": pct,
            "direction": direction,
        },
        "monthly_history": monthly_history,
        "rates": {
            "tiers": rates.get("tiers", []),
            "fixed_charge": rates.get("fixed_charge", 0),
            "currency": "MWK",
        },
        "postpaid_comparison": {
            "estimated_monthly_bill": estimated_postpaid,
            "prepaid_monthly_avg": prepaid_avg,
            "savings_with_prepaid": savings,
            "note": (
                "Postpaid estimate uses MERA-style tiered rates on your recent average consumption. "
                "Prepaid average is based on your actual top-ups via My Utilities."
            ),
        },
        "tips": rates.get("tips", []),
        "recent_transactions": decrypt_transactions_list(meter_txs[:10]),
    }
