"""
Live Meter Engine
=================
Turns sparse inputs (manual readings, successful token purchases) into a
projected meter balance.

A prepaid remaining balance and a cumulative register are stored separately.
Consumption for a prepaid display is measured from the last balance, including
token credits, to the balance on the next confirmed reading. A register
contributes usage only when it increases.

The daily rate is units used divided by the calendar span from the first real
reading in the window to the latest. The live balance decays with that rate
only after two real readings, and only while the latest reading is under
30 days old. Otherwise the last confirmed balance is shown as-is.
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
# A lone small number can still be a prepaid LCD. It is not used once a
# cumulative register (above this) is already on the meter.
PREPAID_DISPLAY_MAX = 2000.0
MIN_INTERVAL_SECONDS = 3600
# Account-bill providers have no remaining-unit balance to count down.
POSTPAID_PROVIDER_CODES = {
    "LWB", "BWB", "NRWB", "NRW", "LLWB", "MRA", "MASM", "DSTV", "GOTV", "STARTIMES",
}


class ReadingConflict(Exception):
    """Two saves both measured from the same previous reading."""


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


def resolve_meter_mode(provider_code: str, previous: Optional[dict] = None) -> str:
    """Lock prepaid vs postpaid. A stored mode on the previous event wins."""
    stored = (previous or {}).get("meter_mode")
    if stored in ("prepaid", "postpaid"):
        return stored
    code = (provider_code or "").upper()
    if code.endswith("_POSTPAID") or code in POSTPAID_PROVIDER_CODES:
        return "postpaid"
    return "prepaid"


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
    current_reading: Optional[float],
    balance_units: Optional[float],
    meter_mode: str = "prepaid",
) -> tuple[float, float, Optional[float]]:
    """Return (units_used, current_reading, balance_units) for a new event.

    Prepaid usage is ``last balance − balance on the LCD``. The last balance
    already includes token credits, so a recharge is not under-counted on the
    next photo. A higher LCD with no matching in-app credit is a token loaded
    on the meter: usage is zero and the stored balance snaps to the LCD.

    A cumulative register counts only when it increases. A drop is a reset or
    a replacement, not consumption.
    """
    prev_reading = float(previous.get("current_reading") or 0) if previous else 0.0
    prev_balance = previous.get("balance_units") if previous else None
    if prev_balance is not None:
        prev_balance = float(prev_balance)

    observed_balance = float(balance_units) if balance_units is not None else None
    observed_register = float(current_reading) if current_reading is not None else None

    # Older clients send the prepaid LCD in the reading field alone.
    register_already = prev_reading > PREPAID_DISPLAY_MAX
    if (
        observed_balance is None
        and observed_register is not None
        and _looks_like_prepaid(observed_register)
        and not register_already
        and meter_mode != "postpaid"
    ):
        observed_balance = observed_register

    if meter_mode == "postpaid":
        if previous and observed_register is not None and prev_reading > 0 and observed_register > prev_reading:
            return round(observed_register - prev_reading, 2), observed_register, None
        stored = observed_register if observed_register is not None else prev_reading
        return 0.0, stored, None

    if (
        previous
        and observed_register is not None
        and prev_reading > PREPAID_DISPLAY_MAX
        and observed_register < prev_reading
    ):
        return 0.0, observed_register, observed_balance

    if (
        previous
        and observed_register is not None
        and prev_reading > 0
        and observed_register > prev_reading
        and (prev_reading > PREPAID_DISPLAY_MAX or observed_register > PREPAID_DISPLAY_MAX)
    ):
        return round(observed_register - prev_reading, 2), observed_register, observed_balance

    baseline = None
    if prev_balance is not None and prev_balance > 0:
        baseline = prev_balance
    elif previous and _looks_like_prepaid(prev_reading) and prev_reading > 0:
        baseline = prev_reading

    if baseline is not None and observed_balance is not None:
        stored = observed_register if observed_register is not None else observed_balance
        if observed_balance < baseline:
            return round(baseline - observed_balance, 2), stored, observed_balance
        return 0.0, stored, observed_balance

    stored = observed_register if observed_register is not None else (observed_balance if observed_balance is not None else prev_reading)
    if observed_balance is None and observed_register is not None and _looks_like_prepaid(observed_register):
        observed_balance = observed_register
    return 0.0, stored, observed_balance


def _without_rate_outliers(intervals: list[tuple[float, float, float]]) -> list[tuple[float, float, float]]:
    """Drop intervals whose daily rate is more than 3× the lower median."""
    if len(intervals) < 2:
        return intervals
    rates = sorted(iv[2] for iv in intervals)
    median = rates[(len(rates) - 1) // 2]
    if median <= 0:
        return intervals
    kept = [iv for iv in intervals if iv[2] <= median * 3]
    return kept or intervals


def compute_daily_average(readings: list[dict]) -> float:
    """Units per day across the calendar span of real readings.

    Quiet days and recharges stay in the span. Intervals shorter than an hour
    do not contribute units. A single short window produces no rate, so the
    balance does not start moving until a second real reading is far enough
    apart. ``readings`` must be sorted ascending.
    """
    dated = [
        r for r in readings
        if _parse_iso(r.get("reading_date")) and not _is_seed_reading(r)
    ]
    if len(dated) < 2:
        return 0.0

    start = _parse_iso(dated[0]["reading_date"])
    end = _parse_iso(dated[-1]["reading_date"])
    span_seconds = (end - start).total_seconds()
    if span_seconds < MIN_INTERVAL_SECONDS:
        return 0.0

    intervals: list[tuple[float, float, float]] = []
    for prev, curr in zip(dated, dated[1:]):
        used = float(curr.get("units_used") or 0)
        if used <= 0:
            continue
        elapsed = (_parse_iso(curr["reading_date"]) - _parse_iso(prev["reading_date"])).total_seconds()
        if elapsed < MIN_INTERVAL_SECONDS:
            continue
        intervals.append((used, elapsed, used / (elapsed / 86400)))

    accepted = _without_rate_outliers(intervals)
    total_units = sum(iv[0] for iv in accepted)
    if total_units <= 0:
        return 0.0
    return total_units / (span_seconds / 86400)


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
    """Project a prepaid balance forward, or hold the last confirmed reading.

    Decay runs only for a prepaid meter with a positive rate and a reading
    newer than ``STALE_AFTER_DAYS``. Postpaid accounts and a missing rate
    keep the last confirmed balance still.
    """
    now = now or datetime.now(timezone.utc)
    mode = resolve_meter_mode(meter.get("provider_code") or "", meter)
    daily_average = float(meter.get("daily_average") or 0)
    reading_at = _parse_iso(meter.get("reading_date")) or now
    hours_elapsed = max((now - reading_at).total_seconds() / 3600, 0.0)
    stale = hours_elapsed > STALE_AFTER_DAYS * 24

    balance = meter.get("balance_units")
    can_project = mode == "prepaid" and balance is not None and daily_average > 0 and not stale

    days_remaining = None
    depletion_at = None
    if can_project:
        usage_per_hour = daily_average / 24
        projected = max(float(balance) - usage_per_hour * hours_elapsed, 0.0)
        days_remaining = projected / daily_average
        depletion_at = (now + timedelta(days=days_remaining)).isoformat()
    else:
        usage_per_hour = 0.0
        projected = float(balance) if balance is not None else None

    return {
        **meter,
        "meter_mode": mode,
        "projected_balance_units": round(projected, 2) if projected is not None else None,
        "usage_per_hour": round(usage_per_hour, 4),
        "projected_days_remaining": round(days_remaining, 1) if days_remaining is not None else None,
        "projected_depletion_at": depletion_at,
        "projection_at": now.isoformat(),
        "hours_since_reading": round(hours_elapsed, 2),
        "is_stale": stale,
        "projection_active": can_project,
        "is_estimate": can_project,
        "last_confirmed_at": meter.get("reading_date"),
    }


async def get_latest_meters(user_id: str) -> list[dict]:
    """Latest event per (meter_number, provider_code) for the user.

    Loads this user's readings and keeps the newest per meter. A global cap
    on the newest events dropped quiet meters once another meter was noisy.
    """
    rows = await db.meter_readings.find(
        {"user_id": user_id}, {"_id": 0}
    ).sort("reading_date", -1).to_list(None)

    latest: dict[str, dict] = {}
    for row in rows:
        key = f"{row['meter_number']}_{row['provider_code']}"
        if key not in latest:
            latest[key] = row
    return list(latest.values())


async def _with_fresh_rate(meter: dict, user_id: str) -> dict:
    """Recompute the daily rate from stored events so one bad row cannot stick."""
    history = await _recent_readings(user_id, meter["meter_number"], meter["provider_code"])
    if not any(r.get("id") == meter.get("id") for r in history):
        history = history + [meter]
    return {**meter, "daily_average": round(compute_daily_average(history), 2)}


async def get_live_snapshot(user_id: str, evaluate_alerts: bool = True) -> dict:
    """Projected state of every monitored meter, plus a summary. Optionally
    re-evaluates alerts against the balance the app is showing."""
    now = datetime.now(timezone.utc)
    meters = []
    for raw in await get_latest_meters(user_id):
        meters.append(project_meter(await _with_fresh_rate(raw, user_id), now))

    if evaluate_alerts:
        for meter in meters:
            shown = meter.get("projected_balance_units")
            if shown is None:
                continue
            # A held balance (no rate, or a stale reading) only alerts when the
            # last confirmed reading itself is low — not because a bad rate
            # counted the meter down to zero.
            await check_meter_alerts(
                user_id,
                meter["meter_number"],
                shown,
                float(meter.get("daily_average") or 0) if meter.get("projection_active") else 0,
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

def _same_observation(existing: dict, current_reading: float, balance_units: Optional[float]) -> bool:
    if abs(float(existing.get("current_reading") or 0) - float(current_reading)) > 0.05:
        return False
    existing_balance = existing.get("balance_units")
    if balance_units is None:
        return existing_balance is None
    if existing_balance is None:
        return False
    return abs(float(existing_balance) - float(balance_units)) <= 0.05


async def record_reading(
    user_id: str,
    meter_number: str,
    provider_code: str,
    current_reading: Optional[float] = None,
    balance_units: Optional[float] = None,
    balance_amount: Optional[float] = None,
    source: str = "manual",
) -> dict:
    """Store a meter reading event and recompute consumption stats.

    A second save that still points at the same previous event is returned
    unchanged when the numbers match, and rejected when they do not.
    """
    if current_reading is None and balance_units is None:
        raise ValueError("current_reading or balance_units is required")

    for attempt in range(2):
        previous = await _latest_reading(user_id, meter_number, provider_code)
        mode = resolve_meter_mode(provider_code, previous)
        units_used, resolved_reading, resolved_balance = consumption_from_previous(
            previous, current_reading, balance_units, meter_mode=mode,
        )
        clash = None
        if previous and previous.get("id"):
            clash = await db.meter_readings.find_one(
                {
                    "user_id": user_id,
                    "meter_number": meter_number,
                    "provider_code": provider_code,
                    "previous_event_id": previous["id"],
                },
                {"_id": 0},
            )
        if clash:
            if clash.get("source") != "recharge" and _same_observation(clash, resolved_reading, resolved_balance):
                return clash
            # A token credit landed first: measure this photo against the new balance.
            if clash.get("source") == "recharge" and attempt == 0:
                continue
            raise ReadingConflict("Another reading was just saved for this meter. Refresh and try again.")

        previous_reading = float(previous.get("current_reading") or 0) if previous else 0.0
        reading = MeterReading(
            user_id=user_id,
            meter_number=meter_number,
            provider_code=provider_code,
            reading_type=_reading_type_for(provider_code),
            current_reading=resolved_reading,
            previous_reading=previous_reading,
            units_used=round(units_used, 2),
            balance_units=resolved_balance,
            balance_amount=balance_amount,
            meter_mode=mode,
            previous_event_id=previous.get("id") if previous else None,
            source=source,
        )
        doc = reading.model_dump()

        history = await _recent_readings(user_id, meter_number, provider_code, days=30)
        daily_average = compute_daily_average(history + [doc])
        doc["daily_average"] = round(daily_average, 2)
        if resolved_balance is not None and daily_average > 0 and mode == "prepaid":
            doc["estimated_days_remaining"] = int(float(resolved_balance) / daily_average)

        await db.meter_readings.insert_one(doc)
        if mode == "prepaid":
            await check_meter_alerts(user_id, meter_number, resolved_balance or 0, daily_average)
        doc.pop("_id", None)
        return doc

    raise ReadingConflict("Another reading was just saved for this meter. Refresh and try again.")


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
    fresh_rate = 0.0
    if previous:
        rated = await _with_fresh_rate(previous, user_id)
        fresh_rate = float(rated.get("daily_average") or 0)
        projected = project_meter(rated, now).get("projected_balance_units")
        base_balance = float(projected or 0)

    reading = MeterReading(
        user_id=user_id,
        meter_number=meter_number,
        provider_code=provider_code,
        reading_type=_reading_type_for(provider_code),
        # Leave the last LCD figure alone. The next photo diffs against balance_units.
        current_reading=float(previous.get("current_reading") or 0) if previous else 0.0,
        previous_reading=float(previous.get("current_reading") or 0) if previous else None,
        units_used=0.0,
        balance_units=round(base_balance + float(units), 2),
        balance_amount=amount,
        daily_average=fresh_rate,
        last_recharge_date=now.isoformat(),
        last_recharge_amount=float(units),
        meter_mode=resolve_meter_mode(provider_code, previous),
        previous_event_id=previous.get("id") if previous else None,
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
