"""
Live Meter Engine
=================
Turns sparse inputs (manual readings, successful token purchases) into a
continuously projected "live" meter state.

How it works:
- Every reading and every recharge is stored as an immutable event in
  ``db.meter_readings``.
- The consumption rate (daily average) is derived from units consumed over the
  *actual elapsed time* between readings — not the number of readings.
- Between events, the balance is projected forward:
  ``projected = last_balance - rate * hours_elapsed``.
- Alerts are evaluated both when an event is written and on every live
  snapshot, with a cooldown so a decaying projection can trigger a low-balance
  notification without spamming the user.
"""
import logging
from datetime import datetime, timezone, timedelta
from typing import Optional

from models.schemas import MeterReading
from utils.database import db
from utils.field_encryption import decrypt_value
from services.push_service import create_and_deliver_notification

logger = logging.getLogger(__name__)

ALERT_COOLDOWN_HOURS = 6
STALE_AFTER_DAYS = 30
UTILITY_TYPES = ("electricity", "water")
# Remaining-units displays (ESCOM/LWB prepaid) sit well below a kWh register.
PREPAID_DISPLAY_MAX = 2000.0


def _parse_iso(value: Optional[str]) -> Optional[datetime]:
    if not value:
        return None
    try:
        parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
        if parsed.tzinfo is None:
            parsed = parsed.replace(tzinfo=timezone.utc)
        return parsed
    except (TypeError, ValueError):
        return None


def _reading_type_for(provider_code: str) -> str:
    return "electricity" if "escom" in (provider_code or "").lower() else "water"


# ============== CONSUMPTION RATE ==============

def _looks_like_prepaid(value: Optional[float]) -> bool:
    return value is not None and 0 < float(value) <= PREPAID_DISPLAY_MAX


def _is_seed_reading(row: dict) -> bool:
    """Enrollment placeholder (current=0, balance=0, no usage) — not a real scan."""
    if (row.get("source") or "") == "recharge":
        return False
    current = float(row.get("current_reading") or 0)
    used = float(row.get("units_used") or 0)
    balance = row.get("balance_units")
    return current == 0 and used == 0 and (balance is None or float(balance) == 0)


def consumption_from_previous(
    previous: Optional[dict],
    current_reading: float,
    balance_units: Optional[float],
) -> tuple[float, float, Optional[float]]:
    """Return (units_used, current_reading, balance_units) for a new event.

    Prepaid meters show remaining units (160.28 → 128.95). That number is often
    saved as current_reading, so a drop is consumption and a rise is a top-up —
    not a kWh register moving.
    """
    prev_reading = float(previous.get("current_reading") or 0) if previous else 0.0
    prev_balance = previous.get("balance_units") if previous else None

    if (
        prev_reading > 0
        and _looks_like_prepaid(prev_reading)
        and _looks_like_prepaid(current_reading)
    ):
        resolved_balance = balance_units if balance_units is not None else current_reading
        if current_reading < prev_reading:
            return round(prev_reading - current_reading, 2), current_reading, resolved_balance
        # Remaining units went up: a recharge was applied on the meter.
        return 0.0, current_reading, resolved_balance

    if prev_reading > 0 and current_reading > prev_reading:
        return round(current_reading - prev_reading, 2), current_reading, balance_units

    if prev_balance is not None and balance_units is not None:
        drop = float(prev_balance) - float(balance_units)
        if drop > 0:
            return round(drop, 2), current_reading, balance_units

    if balance_units is None and _looks_like_prepaid(current_reading):
        balance_units = current_reading
    return 0.0, current_reading, balance_units


def compute_daily_average(readings: list[dict]) -> float:
    """Units consumed per day from intervals that actually recorded usage.

    Elapsed time is the sum of those intervals (minimum window: 1 hour), so a
    seed enrollment row or a recharge in the middle does not dilute the rate.
    ``readings`` must be sorted ascending.
    """
    dated = [
        r for r in readings
        if _parse_iso(r.get("reading_date")) and not _is_seed_reading(r)
    ]
    if len(dated) < 2:
        return 0.0

    total_units = 0.0
    total_seconds = 0.0
    for prev, curr in zip(dated, dated[1:]):
        used = float(curr.get("units_used") or 0)
        if used <= 0:
            continue
        t0 = _parse_iso(prev["reading_date"])
        t1 = _parse_iso(curr["reading_date"])
        elapsed = (t1 - t0).total_seconds()
        if elapsed <= 0:
            continue
        total_units += used
        total_seconds += elapsed

    if total_units <= 0:
        return 0.0
    elapsed_days = max(total_seconds / 86400, 1 / 24)
    return total_units / elapsed_days


async def _recent_readings(user_id: str, meter_number: str, provider_code: str, days: int = 30) -> list[dict]:
    since = (datetime.now(timezone.utc) - timedelta(days=days)).isoformat()
    return await db.meter_readings.find({
        "user_id": user_id,
        "meter_number": meter_number,
        "provider_code": provider_code,
        "reading_date": {"$gte": since},
    }, {"_id": 0}).sort("reading_date", 1).to_list(500)


async def _latest_reading(user_id: str, meter_number: str, provider_code: str) -> Optional[dict]:
    return await db.meter_readings.find_one(
        {"user_id": user_id, "meter_number": meter_number, "provider_code": provider_code},
        {"_id": 0},
        sort=[("reading_date", -1)],
    )


# ============== LIVE PROJECTION ==============

def project_meter(meter: dict, now: Optional[datetime] = None) -> dict:
    """Project a meter's balance forward from its last event to ``now``."""
    now = now or datetime.now(timezone.utc)
    daily_average = float(meter.get("daily_average") or 0)
    usage_per_hour = daily_average / 24

    reading_at = _parse_iso(meter.get("reading_date")) or now
    hours_elapsed = max((now - reading_at).total_seconds() / 3600, 0.0)

    balance = meter.get("balance_units")
    projected = None
    if balance is not None:
        projected = max(float(balance) - usage_per_hour * hours_elapsed, 0.0)

    days_remaining = None
    depletion_at = None
    if projected is not None and daily_average > 0:
        days_remaining = projected / daily_average
        depletion_at = (now + timedelta(days=days_remaining)).isoformat()

    return {
        **meter,
        "projected_balance_units": round(projected, 2) if projected is not None else None,
        "usage_per_hour": round(usage_per_hour, 4),
        "projected_days_remaining": round(days_remaining, 1) if days_remaining is not None else None,
        "projected_depletion_at": depletion_at,
        "projection_at": now.isoformat(),
        "hours_since_reading": round(hours_elapsed, 2),
        "is_stale": hours_elapsed > STALE_AFTER_DAYS * 24,
    }


async def get_latest_meters(user_id: str) -> list[dict]:
    """Latest event per (meter_number, provider_code) for the user."""
    rows = await db.meter_readings.find(
        {"user_id": user_id}, {"_id": 0}
    ).sort("reading_date", -1).to_list(500)

    latest: dict[str, dict] = {}
    for row in rows:
        key = f"{row['meter_number']}_{row['provider_code']}"
        if key not in latest:
            latest[key] = row
    return list(latest.values())


async def get_live_snapshot(user_id: str, evaluate_alerts: bool = True) -> dict:
    """Projected state of every monitored meter, plus a summary. Optionally
    re-evaluates alerts against the projected balances so notifications fire
    even when no new reading has been posted."""
    now = datetime.now(timezone.utc)
    meters = [project_meter(m, now) for m in await get_latest_meters(user_id)]

    if evaluate_alerts:
        for meter in meters:
            projected = meter.get("projected_balance_units")
            if projected is not None:
                await check_meter_alerts(
                    user_id,
                    meter["meter_number"],
                    projected,
                    float(meter.get("daily_average") or 0),
                )

    balances = [m["projected_balance_units"] for m in meters if m.get("projected_balance_units") is not None]
    depletions = [m["projected_days_remaining"] for m in meters if m.get("projected_days_remaining") is not None]

    return {
        "meters": meters,
        "summary": {
            "total_meters": len(meters),
            "total_balance_units": round(sum(balances), 2),
            "low_balance_count": len([b for b in balances if b < 50]),
            "next_depletion_days": min(depletions) if depletions else None,
        },
        "generated_at": now.isoformat(),
    }


# ============== EVENT WRITES ==============

async def record_reading(
    user_id: str,
    meter_number: str,
    provider_code: str,
    current_reading: float,
    balance_units: Optional[float] = None,
    balance_amount: Optional[float] = None,
    source: str = "manual",
) -> dict:
    """Store a meter reading event and recompute consumption stats."""
    previous = await _latest_reading(user_id, meter_number, provider_code)
    previous_reading = float(previous.get("current_reading") or 0) if previous else 0.0
    units_used, current_reading, balance_units = consumption_from_previous(
        previous, current_reading, balance_units
    )

    reading = MeterReading(
        user_id=user_id,
        meter_number=meter_number,
        provider_code=provider_code,
        reading_type=_reading_type_for(provider_code),
        current_reading=current_reading,
        previous_reading=previous_reading,
        units_used=round(units_used, 2),
        balance_units=balance_units,
        balance_amount=balance_amount,
        source=source,
    )
    doc = reading.model_dump()

    history = await _recent_readings(user_id, meter_number, provider_code, days=30)
    daily_average = compute_daily_average(history + [doc])
    doc["daily_average"] = round(daily_average, 2)
    if balance_units is not None and daily_average > 0:
        doc["estimated_days_remaining"] = int(float(balance_units) / daily_average)

    await db.meter_readings.insert_one(doc)
    await check_meter_alerts(user_id, meter_number, balance_units or 0, daily_average)
    doc.pop("_id", None)
    return doc


async def record_recharge(
    user_id: str,
    meter_number: str,
    provider_code: str,
    units: float,
    amount: Optional[float] = None,
    reference: Optional[str] = None,
) -> dict:
    """Credit purchased units onto the meter's live balance. Auto-enrolls the
    meter for monitoring if it isn't tracked yet."""
    now = datetime.now(timezone.utc)
    previous = await _latest_reading(user_id, meter_number, provider_code)

    base_balance = 0.0
    if previous:
        projected = project_meter(previous, now).get("projected_balance_units")
        base_balance = float(projected or 0)

    reading = MeterReading(
        user_id=user_id,
        meter_number=meter_number,
        provider_code=provider_code,
        reading_type=_reading_type_for(provider_code),
        current_reading=float(previous.get("current_reading") or 0) if previous else 0.0,
        previous_reading=float(previous.get("current_reading") or 0) if previous else None,
        units_used=0.0,
        balance_units=round(base_balance + float(units), 2),
        balance_amount=amount,
        daily_average=float(previous.get("daily_average") or 0) if previous else 0.0,
        last_recharge_date=now.isoformat(),
        last_recharge_amount=float(units),
        source="recharge",
    )
    doc = reading.model_dump()
    if reference:
        doc["recharge_reference"] = reference

    daily_average = float(doc.get("daily_average") or 0)
    if daily_average > 0:
        doc["estimated_days_remaining"] = int(doc["balance_units"] / daily_average)

    await db.meter_readings.insert_one(doc)
    doc.pop("_id", None)
    logger.info(
        "Meter %s (%s) credited %.2f units from recharge %s",
        meter_number, provider_code, float(units), reference or "-",
    )
    return doc


async def credit_meter_from_transaction(tx: dict, token_units: Optional[float]) -> Optional[dict]:
    """Hook for the purchase flow: after a successful utility token purchase,
    credit the units to the user's live meter. Never raises."""
    try:
        if not token_units or float(token_units) <= 0:
            return None

        provider = await db.providers.find_one({"code": tx["provider_code"]}, {"_id": 0})
        provider_type = (provider or {}).get("type")
        if provider_type and provider_type not in UTILITY_TYPES:
            return None

        meter_number = decrypt_value(tx.get("account_number", ""))
        if not meter_number:
            return None

        return await record_recharge(
            user_id=tx["user_id"],
            meter_number=meter_number,
            provider_code=tx["provider_code"],
            units=float(token_units),
            amount=float(tx.get("amount") or 0),
            reference=tx.get("reference"),
        )
    except Exception:
        logger.exception("Failed to credit meter from transaction %s", tx.get("id"))
        return None


# ============== ALERTS ==============

async def check_meter_alerts(user_id: str, meter_number: str, balance_units: float, daily_average: float):
    """Evaluate active alerts for a meter, honoring a cooldown between fires."""
    alerts = await db.meter_alerts.find({
        "user_id": user_id,
        "meter_number": meter_number,
        "is_active": True,
    }).to_list(10)

    now = datetime.now(timezone.utc)
    for alert in alerts:
        last_triggered = _parse_iso(alert.get("last_triggered"))
        if last_triggered and (now - last_triggered) < timedelta(hours=ALERT_COOLDOWN_HOURS):
            continue

        triggered = False
        message = ""
        if alert["alert_type"] == "low_balance" and balance_units is not None:
            if 0 <= balance_units < alert["threshold"]:
                triggered = True
                message = f"Low balance alert: {balance_units:.1f} units remaining"
        elif alert["alert_type"] == "high_usage" and daily_average:
            if daily_average > alert["threshold"]:
                triggered = True
                message = f"High usage alert: {daily_average:.1f} units/day"

        if not triggered:
            continue

        await create_and_deliver_notification(
            user_id=user_id,
            title=f"Meter Alert - {meter_number}",
            message=message,
            notification_type="meter_alert",
            data={"meter_number": meter_number, "alert_type": alert["alert_type"]},
        )
        await db.meter_alerts.update_one(
            {"id": alert["id"]},
            {"$set": {"last_triggered": now.isoformat()}},
        )
