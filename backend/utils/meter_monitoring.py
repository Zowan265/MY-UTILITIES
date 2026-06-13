"""
Shared meter monitoring helpers — record recharges after payments and trigger alerts.
"""
import uuid
from datetime import datetime, timezone, timedelta
from typing import Optional

from models.schemas import MeterReading
from utils.database import db
from utils.field_encryption import decrypt_value
from utils.balance_estimate import (
    DEFAULT_DAILY_USAGE,
    RECHARGE_THRESHOLD_UNITS,
    parse_estimate_date,
    estimate_balance,
)

LIVE_SYNC_TTL = timedelta(minutes=15)


UTILITY_RATES = {
    "ESCOM": {
        "name": "ESCOM Electricity",
        "unit": "kWh",
        "fixed_charge": 4250,
        "tiers": [
            {"limit": 50, "rate": 57.72, "label": "Lifeline (0-50 kWh)"},
            {"limit": 500, "rate": 88.78, "label": "Domestic (51-500 kWh)"},
            {"limit": 1000, "rate": 134.26, "label": "Standard (501-1000 kWh)"},
            {"limit": None, "rate": 147.24, "label": "High Usage (1000+ kWh)"},
        ],
        "tips": [
            "Switch to LED bulbs — they use up to 75% less electricity than incandescent bulbs.",
            "Unplug devices on standby — phantom load can add 10% to your bill.",
            "Use a prepaid meter to control spending and avoid surprise postpaid bills.",
            "Run heavy appliances (iron, geyser) during off-peak hours when possible.",
        ],
    },
    "LWB": {
        "name": "Lilongwe Water Board",
        "unit": "m³",
        "fixed_charge": 1500,
        "tiers": [
            {"limit": 10, "rate": 450, "label": "Domestic (0-10 m³)"},
            {"limit": 30, "rate": 680, "label": "Standard (11-30 m³)"},
            {"limit": None, "rate": 920, "label": "High Usage (30+ m³)"},
        ],
        "tips": [
            "Fix dripping taps promptly — a single drip can waste thousands of litres per month.",
            "Collect rainwater for gardening to reduce metered consumption.",
            "Take shorter showers to cut hot-water usage.",
            "Check pipes regularly for hidden leaks under sinks and outside.",
        ],
    },
    "BWB": {
        "name": "Blantyre Water Board",
        "unit": "m³",
        "fixed_charge": 1500,
        "tiers": [
            {"limit": 10, "rate": 450, "label": "Domestic (0-10 m³)"},
            {"limit": 30, "rate": 680, "label": "Standard (11-30 m³)"},
            {"limit": None, "rate": 920, "label": "High Usage (30+ m³)"},
        ],
        "tips": [
            "Fix dripping taps promptly — a single drip can waste thousands of litres per month.",
            "Collect rainwater for gardening to reduce metered consumption.",
            "Take shorter showers to cut hot-water usage.",
            "Check pipes regularly for hidden leaks under sinks and outside.",
        ],
    },
    "NRWB": {
        "name": "Northern Region Water Board",
        "unit": "m³",
        "fixed_charge": 1500,
        "tiers": [
            {"limit": 10, "rate": 450, "label": "Domestic (0-10 m³)"},
            {"limit": 30, "rate": 680, "label": "Standard (11-30 m³)"},
            {"limit": None, "rate": 920, "label": "High Usage (30+ m³)"},
        ],
        "tips": [
            "Fix dripping taps promptly — a single drip can waste thousands of litres per month.",
            "Collect rainwater for gardening to reduce metered consumption.",
            "Take shorter showers to cut hot-water usage.",
            "Check pipes regularly for hidden leaks under sinks and outside.",
        ],
    },
}

UTILITY_PROVIDER_TYPES = {"electricity", "water"}


def plain_account_number(raw: str) -> str:
    if not raw:
        return ""
    return decrypt_value(raw).strip()


def estimate_units(amount: float, token_units: Optional[float] = None) -> float:
    if token_units is not None and token_units > 0:
        return round(float(token_units), 2)
    if amount and amount > 0:
        return round(float(amount) / 50, 2)
    return 0.0


async def check_meter_alerts(
    user_id: str,
    meter_number: str,
    balance_units: float,
    daily_average: float,
):
    """Check and trigger alerts for a meter."""
    alerts = await db.meter_alerts.find(
        {"user_id": user_id, "meter_number": meter_number, "is_active": True}
    ).to_list(10)

    for alert in alerts:
        triggered = False
        message = ""

        if alert["alert_type"] == "low_balance" and balance_units is not None:
            if balance_units < alert["threshold"]:
                triggered = True
                message = f"Low balance alert: {balance_units:.1f} units remaining"

        elif alert["alert_type"] == "high_usage" and daily_average:
            if daily_average > alert["threshold"]:
                triggered = True
                message = f"High usage alert: {daily_average:.1f} units/day"

        if not triggered:
            continue

        await db.notifications.insert_one(
            {
                "id": str(uuid.uuid4()),
                "user_id": user_id,
                "title": f"Meter Alert - {meter_number}",
                "message": message,
                "type": "meter_alert",
                "data": {
                    "meter_number": meter_number,
                    "alert_type": alert["alert_type"],
                },
                "is_read": False,
                "created_at": datetime.now(timezone.utc).isoformat(),
            }
        )
        await db.meter_alerts.update_one(
            {"id": alert["id"]},
            {"$set": {"last_triggered": datetime.now(timezone.utc).isoformat()}},
        )


def _compute_daily_average(history: list) -> float:
    if len(history) <= 1:
        return 0.0
    total_units = sum(r.get("units_used", 0) or 0 for r in history if r.get("units_used"))
    days = max(1, len(history))
    return round(total_units / days, 2)


def _parse_estimate_date(value: Optional[str]) -> Optional[datetime]:
    return parse_estimate_date(value)


async def _sum_tokens_bought_since(
    user_id: str,
    meter_number: str,
    provider_code: str,
    since_iso: str,
) -> float:
    since = _parse_estimate_date(since_iso)
    if not since:
        return 0.0

    txs = await db.transactions.find(
        {
            "user_id": user_id,
            "provider_code": provider_code,
            "status": "success",
            "created_at": {"$gte": since.isoformat()},
        },
        {"_id": 0, "account_number": 1, "amount": 1, "token_units": 1},
    ).to_list(500)

    total = 0.0
    for tx in txs:
        account = plain_account_number(tx.get("account_number", "")) or tx.get(
            "account_number", ""
        )
        if account != meter_number:
            continue
        total += estimate_units(
            float(tx.get("amount") or 0),
            tx.get("token_units"),
        )
    return round(total, 2)


async def _resolve_check_in_baseline(
    user_id: str,
    meter_number: str,
    provider_code: str,
) -> tuple[float, str, str]:
    """Return (last_balance, check_in_date_iso, reading_type)."""
    reading_type = "electricity" if "escom" in provider_code.lower() else "water"

    for source in ("physical_check_in", "manual", "paychangu_live"):
        doc = await db.meter_readings.find_one(
            {
                "user_id": user_id,
                "meter_number": meter_number,
                "provider_code": provider_code,
                "reading_source": source,
                "balance_units": {"$ne": None},
            },
            sort=[("reading_date", -1)],
        )
        if doc and doc.get("balance_units") is not None:
            return (
                float(doc["balance_units"]),
                doc.get("reading_date") or doc.get("created_at") or "",
                reading_type,
            )

    latest = await db.meter_readings.find_one(
        {
            "user_id": user_id,
            "meter_number": meter_number,
            "provider_code": provider_code,
        },
        sort=[("reading_date", -1)],
    )
    if latest:
        balance = latest.get("balance_units")
        if balance is None and latest.get("current_reading") is not None:
            balance = latest.get("current_reading")
        return (
            float(balance or 0),
            latest.get("reading_date") or latest.get("created_at") or "",
            reading_type,
        )

    return 0.0, datetime.now(timezone.utc).isoformat(), reading_type


async def compute_meter_balance_estimate(
    user_id: str,
    meter_number: str,
    provider_code: str,
    *,
    avg_daily_usage: Optional[float] = None,
    as_of: Optional[datetime] = None,
) -> dict:
    """Build a live balance estimate for one meter from stored readings and purchases."""
    last_reading, last_reading_date, reading_type = await _resolve_check_in_baseline(
        user_id, meter_number, provider_code
    )

    if avg_daily_usage is None or avg_daily_usage <= 0:
        week_ago = (datetime.now(timezone.utc) - timedelta(days=7)).isoformat()
        history = await db.meter_readings.find(
            {
                "user_id": user_id,
                "meter_number": meter_number,
                "reading_date": {"$gte": week_ago},
            }
        ).to_list(100)
        computed = _compute_daily_average(history)
        avg_daily_usage = computed or DEFAULT_DAILY_USAGE.get(reading_type, 8.0)

    tokens_bought = await _sum_tokens_bought_since(
        user_id, meter_number, provider_code, last_reading_date
    )

    estimate = estimate_balance(
        last_reading=last_reading,
        last_reading_date=last_reading_date,
        tokens_bought=tokens_bought,
        avg_daily_usage=avg_daily_usage,
        reading_type=reading_type,
        as_of=as_of,
    )
    estimate["meter_number"] = meter_number
    estimate["provider_code"] = provider_code
    estimate["reading_type"] = reading_type
    estimate["unit"] = "kWh" if reading_type == "electricity" else "m³"
    return estimate


async def record_physical_check_in(
    user_id: str,
    meter_number: str,
    provider_code: str,
    current_balance: float,
    *,
    check_in_date: Optional[str] = None,
    use_live_balance: bool = False,
    link_live: bool = True,
) -> dict:
    """Store a verified on-meter balance and optionally link with PayChangu live data."""
    from services.meter_live_provider import fetch_live_meter_status, supports_live_sync

    code = (provider_code or "").upper()
    account = (meter_number or "").strip()
    live_link: Optional[dict] = None
    effective_balance = float(current_balance)

    if supports_live_sync(code) and (use_live_balance or link_live):
        live = await fetch_live_meter_status(code, account)
        if live.get("success"):
            live_link = {
                "balance_units": live.get("balance_units"),
                "has_live_balance": live.get("has_live_balance", False),
                "customer_name": live.get("customer_name"),
                "balance_source": live.get("balance_source"),
                "source": live.get("source", "paychangu_validate"),
            }

        if use_live_balance:
            if not live_link or not live_link.get("has_live_balance") or live_link.get("balance_units") is None:
                raise ValueError("PayChangu live balance is not available for this meter")
            effective_balance = float(live_link["balance_units"])

    when = _parse_estimate_date(check_in_date) or datetime.now(timezone.utc)
    when_iso = when.isoformat()
    reading_type = "electricity" if "escom" in code.lower() else "water"

    week_ago = (datetime.now(timezone.utc) - timedelta(days=7)).isoformat()
    history = await db.meter_readings.find(
        {
            "user_id": user_id,
            "meter_number": account,
            "reading_date": {"$gte": week_ago},
        }
    ).to_list(100)
    daily_average = _compute_daily_average(history) or DEFAULT_DAILY_USAGE.get(
        reading_type, 8.0
    )

    reading = MeterReading(
        user_id=user_id,
        meter_number=account,
        provider_code=code,
        reading_type=reading_type,
        current_reading=effective_balance,
        previous_reading=effective_balance,
        units_used=0,
        balance_units=round(effective_balance, 2),
        daily_average=daily_average,
        reading_source="physical_check_in",
        reading_date=when_iso,
        live_sync_at=datetime.now(timezone.utc).isoformat() if live_link else None,
    )
    doc = reading.model_dump()
    if live_link:
        doc["paychangu_live_balance"] = live_link.get("balance_units")
        doc["paychangu_linked"] = bool(live_link.get("has_live_balance"))
        if (
            live_link.get("balance_units") is not None
            and not use_live_balance
        ):
            doc["balance_variance"] = round(
                effective_balance - float(live_link["balance_units"]), 2
            )

    await db.meter_readings.insert_one(doc)
    doc.pop("_id", None)

    estimate = await compute_meter_balance_estimate(
        user_id, account, code, avg_daily_usage=daily_average, as_of=when
    )
    await check_meter_alerts(
        user_id,
        account,
        estimate["estimated_balance_units"],
        daily_average,
    )

    sync_result = None
    if link_live and supports_live_sync(code):
        sync_result = await sync_live_meter_reading(
            user_id, account, code, force=True
        )
        if sync_result.get("live_sync"):
            live_link = {**(live_link or {}), "live_sync": sync_result["live_sync"]}

    return {
        "check_in": doc,
        "estimate": estimate,
        "live_link": live_link,
        "used_live_balance": use_live_balance,
        "paychangu_sync": sync_result,
    }


async def get_check_in_live_prefill(
    user_id: str,
    meter_number: str,
    provider_code: str,
) -> dict:
    """Return PayChangu live balance to prefill the physical check-in form."""
    from services.meter_live_provider import supports_live_sync

    code = (provider_code or "").upper()
    account = (meter_number or "").strip()
    if not supports_live_sync(code):
        return {
            "supports_live_sync": False,
            "paychangu_available": False,
            "message": f"Live balance is not supported for {code}",
        }

    existing = await get_live_sync_status(user_id, account, code)
    live_sync = existing if _live_sync_is_fresh(existing) else None
    sync_result = None

    if not live_sync:
        sync_result = await sync_live_meter_reading(user_id, account, code, force=True)
        live_sync = sync_result.get("live_sync") or existing

    if not live_sync:
        return {
            "supports_live_sync": True,
            "paychangu_available": False,
            "message": sync_result.get("message") if sync_result else "No PayChangu data yet",
        }

    return {
        "supports_live_sync": True,
        "paychangu_available": bool(live_sync.get("has_live_balance")),
        "paychangu_balance_units": live_sync.get("balance_units"),
        "customer_name": live_sync.get("customer_name"),
        "synced_at": live_sync.get("synced_at"),
        "balance_source": live_sync.get("balance_source"),
        "live_sync": live_sync,
    }


async def record_payment_for_monitoring(
    user_id: str,
    provider_code: str,
    account_number: str,
    amount: float,
    token_units: Optional[float] = None,
):
    """
    After a successful utility payment, credit meter balance and store a reading snapshot.
    """
    account = plain_account_number(account_number) or account_number
    if not account:
        return None

    provider = await db.providers.find_one({"code": provider_code}, {"_id": 0})
    if not provider or provider.get("type") not in UTILITY_PROVIDER_TYPES:
        return None

    units_added = estimate_units(amount, token_units)
    previous = await db.meter_readings.find_one(
        {
            "user_id": user_id,
            "meter_number": account,
            "provider_code": provider_code,
        },
        sort=[("reading_date", -1)],
    )

    prev_balance = (previous or {}).get("balance_units") or 0
    prev_reading = (previous or {}).get("current_reading") or 0
    new_balance = round(prev_balance + units_added, 2)

    week_ago = (datetime.now(timezone.utc) - timedelta(days=7)).isoformat()
    history = await db.meter_readings.find(
        {
            "user_id": user_id,
            "meter_number": account,
            "reading_date": {"$gte": week_ago},
        }
    ).to_list(100)

    daily_average = _compute_daily_average(history)
    estimated_days = (
        int(new_balance / daily_average) if new_balance and daily_average > 0 else None
    )

    now = datetime.now(timezone.utc).isoformat()
    reading = MeterReading(
        user_id=user_id,
        meter_number=account,
        provider_code=provider_code,
        reading_type="electricity" if "escom" in provider_code.lower() else "water",
        current_reading=prev_reading,
        previous_reading=prev_reading,
        units_used=0,
        balance_units=new_balance,
        balance_amount=round(amount, 2) if amount else None,
        daily_average=daily_average,
        estimated_days_remaining=estimated_days,
        last_recharge_date=now,
        last_recharge_amount=amount,
        reading_date=now,
    )

    await db.meter_readings.insert_one(reading.model_dump())
    await check_meter_alerts(user_id, account, new_balance, daily_average)
    return reading.model_dump()


async def sync_monitoring_from_transactions(user_id: str):
    """Backfill meter balances from purchase history when monitoring is behind."""
    providers = await db.providers.find({}, {"_id": 0}).to_list(50)
    utility_codes = {
        p["code"] for p in providers if p.get("type") in UTILITY_PROVIDER_TYPES
    }

    txs = await db.transactions.find(
        {"user_id": user_id, "status": "success"},
        {"_id": 0},
    ).sort("created_at", 1).to_list(2000)

    grouped: dict[str, dict] = {}
    for tx in txs:
        code = tx.get("provider_code")
        if code not in utility_codes:
            continue
        account = plain_account_number(tx.get("account_number", ""))
        if not account:
            continue
        key = f"{account}_{code}"
        if key not in grouped:
            grouped[key] = {
                "account": account,
                "provider_code": code,
                "total_units": 0.0,
                "last_amount": 0.0,
                "last_tx": tx,
            }
        units = estimate_units(float(tx.get("amount") or 0), tx.get("token_units"))
        grouped[key]["total_units"] += units
        grouped[key]["last_amount"] = float(tx.get("amount") or 0)
        grouped[key]["last_tx"] = tx

    for data in grouped.values():
        existing_sync = await get_live_sync_status(
            user_id, data["account"], data["provider_code"]
        )
        if existing_sync and existing_sync.get("has_live_balance") and _live_sync_is_fresh(existing_sync):
            continue

        latest = await db.meter_readings.find_one(
            {
                "user_id": user_id,
                "meter_number": data["account"],
                "provider_code": data["provider_code"],
            },
            sort=[("reading_date", -1)],
        )
        current_balance = (latest or {}).get("balance_units") or 0
        target = round(data["total_units"], 2)
        if target <= current_balance + 0.01:
            continue
        diff_units = round(target - current_balance, 2)
        await record_payment_for_monitoring(
            user_id=user_id,
            provider_code=data["provider_code"],
            account_number=data["account"],
            amount=data["last_amount"],
            token_units=diff_units,
        )


async def on_utility_payment_success(tx: dict, token_units: Optional[float] = None):
    """Hook called after any successful utility token issuance."""
    account = plain_account_number(tx.get("account_number", ""))
    if not account:
        return None
    return await record_payment_for_monitoring(
        user_id=tx["user_id"],
        provider_code=tx["provider_code"],
        account_number=account,
        amount=float(tx.get("amount") or 0),
        token_units=token_units if token_units is not None else tx.get("token_units"),
    )


def get_utility_rates(provider_code: str) -> Optional[dict]:
    return UTILITY_RATES.get(provider_code.upper())


def calculate_postpaid_bill(units: float, provider_code: str) -> float:
    """Estimate a monthly postpaid bill from consumption units."""
    rates = get_utility_rates(provider_code)
    if not rates or units <= 0:
        return float(rates["fixed_charge"]) if rates else 0.0

    bill = float(rates["fixed_charge"])
    remaining = units
    prev_limit = 0

    for tier in rates["tiers"]:
        tier_limit = tier["limit"]
        if tier_limit is None:
            bill += remaining * tier["rate"]
            break
        band_size = tier_limit - prev_limit
        band_units = min(remaining, band_size)
        if band_units > 0:
            bill += band_units * tier["rate"]
            remaining -= band_units
        prev_limit = tier_limit
        if remaining <= 0:
            break

    return round(bill, 0)


def _live_sync_key(user_id: str, meter_number: str, provider_code: str) -> dict:
    return {
        "user_id": user_id,
        "meter_number": meter_number,
        "provider_code": provider_code,
    }


async def get_live_sync_status(user_id: str, meter_number: str, provider_code: str) -> Optional[dict]:
    doc = await db.meter_live_sync.find_one(
        _live_sync_key(user_id, meter_number, provider_code),
        {"_id": 0},
    )
    return doc


def _live_sync_is_fresh(doc: Optional[dict]) -> bool:
    if not doc or not doc.get("synced_at"):
        return False
    try:
        synced = datetime.fromisoformat(doc["synced_at"].replace("Z", "+00:00"))
        if synced.tzinfo is None:
            synced = synced.replace(tzinfo=timezone.utc)
        return datetime.now(timezone.utc) - synced < LIVE_SYNC_TTL
    except (ValueError, TypeError):
        return False


async def _apply_live_status_to_reading(
    user_id: str,
    meter_number: str,
    provider_code: str,
    live: dict,
) -> Optional[dict]:
    """Write a meter_readings snapshot from PayChangu live validate data."""
    previous = await db.meter_readings.find_one(
        {
            "user_id": user_id,
            "meter_number": meter_number,
            "provider_code": provider_code,
        },
        sort=[("reading_date", -1)],
    )

    prev_reading = (previous or {}).get("current_reading") or 0
    live_reading = live.get("current_reading")
    live_balance = live.get("balance_units")
    current_reading = live_reading if live_reading is not None else prev_reading

    units_used = None
    if live_reading is not None and prev_reading > 0 and live_reading >= prev_reading:
        units_used = round(live_reading - prev_reading, 2)

    week_ago = (datetime.now(timezone.utc) - timedelta(days=7)).isoformat()
    history = await db.meter_readings.find(
        {
            "user_id": user_id,
            "meter_number": meter_number,
            "reading_date": {"$gte": week_ago},
        }
    ).to_list(100)
    daily_average = _compute_daily_average(history)

    if live_balance is None and previous:
        live_balance = previous.get("balance_units")

    estimated_days = None
    if live_balance and daily_average > 0:
        estimated_days = int(live_balance / daily_average)

    now = datetime.now(timezone.utc).isoformat()
    reading = MeterReading(
        user_id=user_id,
        meter_number=meter_number,
        provider_code=provider_code,
        reading_type="electricity" if "escom" in provider_code.lower() else "water",
        current_reading=current_reading,
        previous_reading=prev_reading,
        units_used=units_used or 0,
        balance_units=live_balance,
        balance_amount=live.get("balance_amount"),
        daily_average=daily_average,
        estimated_days_remaining=estimated_days,
        reading_source="paychangu_live" if live.get("has_live_balance") else "paychangu_validate",
        live_sync_at=now,
        reading_date=now,
    )
    doc = reading.model_dump()
    await db.meter_readings.insert_one(doc)
    doc.pop("_id", None)

    if live_balance is not None:
        await check_meter_alerts(user_id, meter_number, live_balance, daily_average)

    return doc


async def _save_live_sync_record(
    user_id: str,
    meter_number: str,
    provider_code: str,
    live: dict,
) -> dict:
    now = datetime.now(timezone.utc)
    record = {
        **_live_sync_key(user_id, meter_number, provider_code),
        "synced_at": now.isoformat(),
        "expires_at": (now + LIVE_SYNC_TTL).isoformat(),
        "source": live.get("source", "paychangu_validate"),
        "balance_source": live.get("balance_source", "none"),
        "customer_name": live.get("customer_name"),
        "balance_units": live.get("balance_units"),
        "balance_amount": live.get("balance_amount"),
        "has_live_balance": live.get("has_live_balance", False),
        "validation_degraded": live.get("validation_degraded", False),
        "valid": live.get("valid", False),
        "message": live.get("message"),
        "paychangu_fields": list((live.get("raw") or {}).keys()),
    }
    await db.meter_live_sync.update_one(
        _live_sync_key(user_id, meter_number, provider_code),
        {"$set": record},
        upsert=True,
    )
    return record


async def sync_live_meter_reading(
    user_id: str,
    meter_number: str,
    provider_code: str,
    *,
    force: bool = False,
) -> dict:
    """
    Sync meter status from PayChangu validate (cached 15 minutes unless force=True).
    """
    from services.meter_live_provider import fetch_live_meter_status, supports_live_sync

    account = (meter_number or "").strip()
    code = (provider_code or "").upper()
    if not account:
        return {"synced": False, "message": "Meter number is required"}
    if not supports_live_sync(code):
        return {"synced": False, "message": f"Live sync not supported for {code}"}

    existing = await get_live_sync_status(user_id, account, code)
    if not force and _live_sync_is_fresh(existing):
        return {
            "synced": False,
            "cached": True,
            "message": "Using cached PayChangu status",
            "live_sync": existing,
        }

    live = await fetch_live_meter_status(code, account)
    if not live.get("success"):
        return {
            "synced": False,
            "message": live.get("message", "Could not fetch live meter status"),
            "live_sync": existing,
        }

    reading = None
    if live.get("has_live_balance") or live.get("current_reading") is not None:
        reading = await _apply_live_status_to_reading(user_id, account, code, live)
    elif not await db.meter_readings.find_one(
        _live_sync_key(user_id, account, code)
    ):
        # First-time validate: register meter with zero balance until live data exists
        seed = MeterReading(
            user_id=user_id,
            meter_number=account,
            provider_code=code,
            reading_type="electricity" if "escom" in code.lower() else "water",
            current_reading=0,
            balance_units=0,
            reading_source="paychangu_validate",
            live_sync_at=datetime.now(timezone.utc).isoformat(),
        )
        reading = seed.model_dump()
        await db.meter_readings.insert_one(reading)

    sync_record = await _save_live_sync_record(user_id, account, code, live)
    return {
        "synced": True,
        "cached": False,
        "has_live_balance": live.get("has_live_balance", False),
        "balance_source": live.get("balance_source"),
        "customer_name": live.get("customer_name"),
        "balance_units": live.get("balance_units"),
        "message": live.get("message"),
        "reading": reading,
        "live_sync": sync_record,
    }


async def sync_all_live_meters_for_user(user_id: str, *, force: bool = False) -> list[dict]:
    """Sync all monitored utility meters when cache is stale."""
    from services.meter_live_provider import supports_live_sync

    meters = await db.meter_readings.find({"user_id": user_id}, {"_id": 0}).to_list(200)
    seen = set()
    results = []

    for meter in meters:
        account = meter.get("meter_number")
        code = (meter.get("provider_code") or "").upper()
        key = f"{account}_{code}"
        if not account or key in seen or not supports_live_sync(code):
            continue
        seen.add(key)

        if not force:
            existing = await get_live_sync_status(user_id, account, code)
            if _live_sync_is_fresh(existing):
                continue

        results.append(await sync_live_meter_reading(user_id, account, code, force=force))

    return results


async def enrich_meters_with_live_sync(user_id: str, meters: list[dict]) -> list[dict]:
    """Attach PayChangu live_sync metadata and balance estimates to dashboard rows."""
    sync_docs = await db.meter_live_sync.find({"user_id": user_id}, {"_id": 0}).to_list(100)
    by_key = {
        f"{d['meter_number']}_{d['provider_code']}": d
        for d in sync_docs
    }
    enriched = []
    for meter in meters:
        key = f"{meter.get('meter_number')}_{meter.get('provider_code')}"
        row = dict(meter)
        if key in by_key:
            row["live_sync"] = by_key[key]

        meter_number = meter.get("meter_number")
        provider_code = meter.get("provider_code")
        if meter_number and provider_code:
            estimate = await compute_meter_balance_estimate(
                user_id, meter_number, provider_code
            )
            row["balance_estimate"] = estimate

            live = row.get("live_sync") or {}
            if live.get("has_live_balance") and live.get("balance_units") is not None:
                row["effective_balance_units"] = live["balance_units"]
                row["balance_source"] = "paychangu_live"
            else:
                row["effective_balance_units"] = estimate["estimated_balance_units"]
                row["balance_source"] = "estimated"

        enriched.append(row)
    return enriched

