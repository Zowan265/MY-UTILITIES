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

Every projection carries freshness: when the last manual or OCR reading was,
and a confidence score that falls as that reading ages and when few readings
exist. Prepaid meters with no real reading for several days get a scan nudge.
"""
import logging
import math
import os
from datetime import datetime, timezone, timedelta
from typing import Optional
from urllib.parse import quote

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
# Manual, OCR, and a utility feed. Recharges, pasted ESCOM token SMS, and
# enrollment seeds are not real scans, so they do not reset the scan-nudge clock.
REAL_READING_SOURCES = {"manual", "ocr", "api"}
CREDIT_SOURCES = {"recharge", "sms"}


def _env_int(name: str, default: int) -> int:
    raw = (os.environ.get(name) or "").strip()
    if not raw:
        return default
    try:
        return max(int(raw), 1)
    except ValueError:
        logger.warning("Ignoring invalid %s=%r", name, raw)
        return default


# Remind a prepaid user to photograph the meter after this many days without
# a real reading. One nudge per cooldown, so a quiet meter is not spammed.
SCAN_NUDGE_AFTER_DAYS = _env_int("SCAN_NUDGE_AFTER_DAYS", 3)
SCAN_NUDGE_COOLDOWN_HOURS = _env_int("SCAN_NUDGE_COOLDOWN_HOURS", 24)
# A low-balance shortcut suggests enough money for about a week of recent use.
TOPUP_COVER_DAYS = 7
# MWK per unit when this meter has no recharge that pairs money with units.
# Domestic-band stand-ins; the buy form leaves the figure editable.
FALLBACK_MWK_PER_UNIT = {"electricity": 90.0, "water": 680.0}
MAX_SUGGESTED_AMOUNT = 1_000_000
# Usage above this daily rate is implausible when the meter has no history yet.
# With history, the bar is IMPLAUSIBLE_RATE_MULTIPLIER times the usual rate.
IMPLAUSIBLE_DAILY_WITHOUT_HISTORY = 120.0
IMPLAUSIBLE_RATE_MULTIPLIER = 8.0
IMPLAUSIBLE_MIN_UNITS = 20.0
# A prepaid balance that jumps by this much with no in-app recharge is flagged.
UNEXPLAINED_RISE_UNITS = 200.0
MAX_READING = 99_999_999.0
MAX_PREPAID_BALANCE = 100_000.0


class ReadingConflict(Exception):
    """Two saves both measured from the same previous reading."""


class ReadingRejected(Exception):
    """The submitted numbers disagree with this meter's recent history."""

    def __init__(self, message: str, *, code: str, can_override: bool):
        super().__init__(message)
        self.code = code
        self.can_override = can_override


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


def _is_credit_source(source: Optional[str]) -> bool:
    """In-app recharges and imported ESCOM token SMS add units. They are not scans."""
    return (source or "") in CREDIT_SOURCES


def _is_seed_reading(row: dict) -> bool:
    """Enrollment placeholder (current=0, balance=0, no usage) — not a real scan."""
    if _is_credit_source(row.get("source")):
        return False
    current = float(row.get("current_reading") or 0)
    used = float(row.get("units_used") or 0)
    balance = row.get("balance_units")
    return current == 0 and used == 0 and (balance is None or float(balance) == 0)


def _is_real_reading(row: dict) -> bool:
    """A person (or a utility feed) observed the meter. Recharges and seeds are not."""
    source = row.get("source") or "manual"
    if source not in REAL_READING_SOURCES:
        return False
    if _is_seed_reading(row):
        return False
    if row.get("balance_units") is None and not row.get("current_reading"):
        return False
    return True


def _reading_age_days(when: datetime, now: datetime) -> float:
    return max((now - when).total_seconds() / 86400.0, 0.0)


def reading_age_phrase(age_days: float) -> str:
    """'today', '1 day ago', '4 days ago'."""
    if age_days < 1:
        return "today"
    rounded = max(1, int(round(age_days)))
    if rounded == 1:
        return "1 day ago"
    return f"{rounded} days ago"


def _elapsed_phrase(elapsed_days: float) -> str:
    hours = elapsed_days * 24
    if hours < 36:
        rounded = max(1, int(round(hours)))
        unit = "hour" if rounded == 1 else "hours"
        return f"{rounded} {unit}"
    rounded = max(1, int(round(elapsed_days)))
    unit = "day" if rounded == 1 else "days"
    return f"{rounded} {unit}"


def _confidence_level(score: float) -> str:
    if score >= 0.72:
        return "high"
    if score >= 0.4:
        return "medium"
    if score > 0:
        return "low"
    return "none"


def _estimate_confidence(count: int, age_days: float) -> float:
    """0–1. More confirmed readings raise it; age decays it with a ~10 day half-ish life.

    One fresh reading is about 0.70 (medium). Three fresh readings are 1.0.
    Four days later a two-reading meter is about 0.64. A single reading two
    weeks old falls under 0.25 (low).
    """
    if count <= 0:
        return 0.0
    count_factor = min(1.0, 0.45 + 0.25 * count)
    age_factor = math.exp(-max(age_days, 0.0) / 10.0)
    return round(min(1.0, count_factor * age_factor), 2)


def describe_estimate(
    meter: dict,
    real_readings: Optional[list[dict]],
    now: datetime,
    *,
    is_estimate: bool,
) -> dict:
    """Freshness context for a projected or held balance.

    ``real_readings`` is the meter's manual/OCR history. When omitted, only
    ``meter`` itself is considered, so a just-saved reading still gets a label.
    """
    rows = list(real_readings) if real_readings is not None else []
    if real_readings is None and meter.get("reading_date"):
        rows = [meter]
    elif meter.get("id") and not any(r.get("id") == meter.get("id") for r in rows):
        if meter.get("reading_date"):
            rows = rows + [meter]

    reals = [r for r in rows if _is_real_reading(r)]
    latest_at = None
    for row in reals:
        parsed = _parse_iso(row.get("reading_date"))
        if parsed is not None and (latest_at is None or parsed > latest_at):
            latest_at = parsed

    count = len(reals)
    age_days = _reading_age_days(latest_at, now) if latest_at is not None else None
    score = _estimate_confidence(count, age_days or 0.0)
    level = _confidence_level(score) if count else "none"

    if count <= 0:
        label = "Estimated, no meter reading yet" if is_estimate else "No meter reading yet"
    else:
        when = reading_age_phrase(age_days or 0.0)
        if is_estimate:
            label = f"Estimated, last reading {when}"
        elif (age_days or 0) >= 1:
            label = f"Last reading {when}"
        elif count < 2:
            label = "Last reading today"
        else:
            label = "Confirmed today"
        if level in ("high", "medium", "low") and (is_estimate or (age_days or 0) >= 1):
            label = f"{label} · {level} confidence"

    return {
        "last_real_reading_at": latest_at.isoformat() if latest_at is not None else None,
        "days_since_real_reading": round(age_days, 1) if age_days is not None else None,
        "real_reading_count": count,
        "estimate_confidence": score,
        "estimate_confidence_level": level,
        "estimate_label": label,
    }


def normalize_submitted_reading(
    previous: Optional[dict],
    current_reading: Optional[float],
    balance_units: Optional[float],
    meter_mode: str,
) -> tuple[Optional[float], Optional[float]]:
    """Keep a cumulative register when a scan only captured the prepaid LCD.

    OCR often copies the one number on the display into both fields. That
    number is the remaining balance, not a register reset.
    """
    if previous is None or meter_mode == "postpaid" or current_reading is None:
        return current_reading, balance_units
    prev_reading = float(previous.get("current_reading") or 0)
    if prev_reading <= PREPAID_DISPLAY_MAX or not _looks_like_prepaid(current_reading):
        return current_reading, balance_units
    if balance_units is None or abs(float(balance_units) - float(current_reading)) <= 0.05:
        balance = float(balance_units) if balance_units is not None else float(current_reading)
        return prev_reading, balance
    return current_reading, balance_units


def _ok_reading() -> dict:
    return {"ok": True, "message": "", "code": "ok", "can_override": False}


def _reject(message: str, code: str, *, can_override: bool) -> dict:
    return {"ok": False, "message": message, "code": code, "can_override": can_override}


def rejection_for(assessment: dict, acknowledge_anomaly: bool) -> Optional[dict]:
    """The assessment to raise, or None when the save may proceed."""
    if assessment.get("ok"):
        return None
    if acknowledge_anomaly and assessment.get("can_override"):
        return None
    return assessment


def assess_reading(
    previous: Optional[dict],
    history: list[dict],
    current_reading: Optional[float],
    balance_units: Optional[float],
    meter_mode: str,
    now: datetime,
) -> dict:
    """Check a reading against this meter's history before it is stored.

    Hard failures (negative, absurd magnitude) cannot be overridden. A register
    that moves backwards, or usage that the recent rate cannot explain, is
    flagged and can be saved once the user confirms the number is really what
    the meter shows.
    """
    if current_reading is not None and float(current_reading) < 0:
        return _reject("A meter reading cannot be negative.", "invalid", can_override=False)
    if balance_units is not None and float(balance_units) < 0:
        return _reject("A prepaid balance cannot be negative.", "invalid", can_override=False)
    if current_reading is not None and float(current_reading) > MAX_READING:
        return _reject(
            "That reading is far outside a normal meter display. Check the number.",
            "invalid",
            can_override=False,
        )
    if balance_units is not None and float(balance_units) > MAX_PREPAID_BALANCE:
        return _reject(
            "That balance is too large to be a prepaid display. Check the number.",
            "invalid",
            can_override=False,
        )
    if previous is None:
        return _ok_reading()

    prev_reading = float(previous.get("current_reading") or 0)
    observed_register = float(current_reading) if current_reading is not None else None
    register_dropped = (
        observed_register is not None
        and prev_reading > 0
        and observed_register + 0.5 < prev_reading
    )
    if register_dropped and meter_mode == "postpaid":
        return _reject(
            f"The meter reading went from {prev_reading:.2f} down to {observed_register:.2f}. "
            "A postpaid register only increases — check that you read the right number.",
            "wrong_direction",
            can_override=True,
        )
    if register_dropped and meter_mode != "postpaid" and prev_reading > PREPAID_DISPLAY_MAX:
        # A matching prepaid LCD is rewritten onto the balance before this runs.
        # Anything still below the stored register is a backwards dial.
        if _looks_like_prepaid(observed_register) and (
            balance_units is None or abs(float(balance_units) - observed_register) <= 0.05
        ):
            return _reject(
                f"This looks like a prepaid balance ({observed_register:.2f}), not the cumulative "
                f"register ({prev_reading:.2f}). Enter it as the prepaid balance.",
                "wrong_direction",
                can_override=True,
            )
        return _reject(
            f"The cumulative register went from {prev_reading:.2f} down to {observed_register:.2f}. "
            "Registers only increase — check that you read the right number.",
            "wrong_direction",
            can_override=True,
        )

    units_used, _stored, resolved_balance = consumption_from_previous(
        previous, current_reading, balance_units, meter_mode=meter_mode,
    )
    prev_at = _parse_iso(previous.get("reading_date"))
    elapsed_days = None
    if prev_at is not None:
        elapsed_days = max((now - prev_at).total_seconds() / 86400.0, 1 / 24)

    if units_used >= IMPLAUSIBLE_MIN_UNITS and elapsed_days is not None:
        implied = units_used / elapsed_days
        historical = compute_daily_average(history) if history else 0.0
        limit = (
            max(historical * IMPLAUSIBLE_RATE_MULTIPLIER, 40.0)
            if historical > 0
            else IMPLAUSIBLE_DAILY_WITHOUT_HISTORY
        )
        if implied > limit:
            window = _elapsed_phrase(elapsed_days)
            if historical > 0:
                message = (
                    f"This reading uses {units_used:.1f} units in {window}, about {implied:.0f} units/day. "
                    f"This meter usually uses about {historical:.0f} units/day. Check the number on the display."
                )
            else:
                message = (
                    f"This reading uses {units_used:.1f} units in {window}, about {implied:.0f} units/day, "
                    "which is far above a normal household meter. Check the number on the display."
                )
            return _reject(message, "implausible_usage", can_override=True)

    if meter_mode != "postpaid" and resolved_balance is not None:
        prev_balance = previous.get("balance_units")
        baseline = float(prev_balance) if prev_balance is not None else None
        if baseline is None and _looks_like_prepaid(prev_reading):
            baseline = prev_reading
        if baseline is not None and resolved_balance > baseline + 0.5:
            rise = resolved_balance - baseline
            steep = baseline >= 10 and rise > baseline * 3 and rise >= 40
            if rise >= UNEXPLAINED_RISE_UNITS or steep:
                return _reject(
                    f"Balance rose from {baseline:.2f} to {resolved_balance:.2f} without a recharge in the app. "
                    "Check the number, or save it if you loaded a token on the meter.",
                    "implausible_usage",
                    can_override=True,
                )

    return _ok_reading()


def scan_nudge_decision(
    *,
    meter_number: str,
    provider_code: str,
    meter_mode: Optional[str],
    readings: list[dict],
    now: datetime,
    last_nudged_at: Optional[datetime] = None,
    after_days: int = SCAN_NUDGE_AFTER_DAYS,
    cooldown_hours: int = SCAN_NUDGE_COOLDOWN_HOURS,
) -> Optional[dict]:
    """Return a scan reminder, or None when this meter should stay quiet.

    Postpaid accounts are skipped: they have no prepaid balance to count down.
    A recharge does not reset the clock — only a manual or OCR reading does.
    With no real reading yet, the clock starts at enrollment.
    """
    mode = resolve_meter_mode(provider_code, {"meter_mode": meter_mode} if meter_mode else None)
    if mode != "prepaid":
        return None
    if last_nudged_at is not None and (now - last_nudged_at) < timedelta(hours=cooldown_hours):
        return None

    reals = [r for r in readings if _is_real_reading(r)]
    if reals:
        dates = [_parse_iso(r.get("reading_date")) for r in reals]
        anchor = max(d for d in dates if d is not None) if any(dates) else None
    else:
        dates = [_parse_iso(r.get("reading_date")) for r in readings]
        parsed = [d for d in dates if d is not None]
        anchor = min(parsed) if parsed else None
    if anchor is None:
        return None
    age = now - anchor
    if age < timedelta(days=after_days):
        return None
    days = max(int(age.total_seconds() // 86400), 1)
    day_word = "day" if days == 1 else "days"
    return {
        "days_since_real_reading": days,
        "title": "Scan your meter",
        "message": (
            f"No real reading on meter {meter_number} for {days} {day_word}. "
            "Scan the display so the balance is not just an estimate."
        ),
    }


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


async def _sample_real_readings(user_id: str, meter_number: str, provider_code: str) -> list[dict]:
    """Newest manual/OCR observations, seeds removed."""
    rows = await db.meter_readings.find({
        "user_id": user_id,
        "meter_number": meter_number,
        "provider_code": provider_code,
        "source": {"$in": sorted(REAL_READING_SOURCES)},
    }, {"_id": 0}).sort("reading_date", -1).to_list(40)
    return [row for row in rows if _is_real_reading(row)]


async def _oldest_reading(user_id: str, meter_number: str, provider_code: str) -> Optional[dict]:
    return await db.meter_readings.find_one(
        {"user_id": user_id, "meter_number": meter_number, "provider_code": provider_code},
        {"_id": 0},
        sort=[("reading_date", 1)],
    )


async def _recent_unit_price(user_id: str, meter_number: str, provider_code: str) -> Optional[float]:
    """MWK per unit from the latest priced recharge on this meter."""
    row = await db.meter_readings.find_one(
        {
            "user_id": user_id,
            "meter_number": meter_number,
            "provider_code": provider_code,
            "source": "recharge",
            "balance_amount": {"$gt": 0},
            "last_recharge_amount": {"$gt": 0},
        },
        {"_id": 0, "balance_amount": 1, "last_recharge_amount": 1},
        sort=[("reading_date", -1)],
    )
    if not row:
        return None
    return unit_price_from_recharges([{"source": "recharge", **row}])


async def _provider_for_meter(user_id: str, meter_number: str) -> tuple[Optional[str], Optional[str]]:
    row = await db.meter_readings.find_one(
        {"user_id": user_id, "meter_number": meter_number},
        {"_id": 0, "provider_code": 1, "meter_mode": 1},
        sort=[("reading_date", -1)],
    )
    if not row:
        return None, None
    return row.get("provider_code"), row.get("meter_mode")


def round_topup_amount(amount: float) -> int:
    """Round up to a note people actually buy, and keep an exact step as-is.

    Under MWK 1,000 the step is 100. Under 10,000 it is 500. Above that it is
    1,000. The floor is the platform minimum (100) and the ceiling is one million.
    """
    if amount <= 0:
        return 0
    if amount <= 100:
        return 100
    if amount < 1_000:
        step = 100
    elif amount < 10_000:
        step = 500
    else:
        step = 1_000
    steps = float(amount) / step
    nearest = round(steps)
    if abs(steps - nearest) < 1e-6:
        rounded = int(nearest) * step
    else:
        rounded = int(math.ceil(steps - 1e-9)) * step
    return min(max(rounded, 100), MAX_SUGGESTED_AMOUNT)


def suggest_topup_amount(daily_average: float, unit_price: Optional[float]) -> Optional[int]:
    """MWK for about seven days of recent usage. None when there is no rate or price."""
    if not daily_average or daily_average <= 0:
        return None
    if not unit_price or unit_price <= 0:
        return None
    return round_topup_amount(float(daily_average) * TOPUP_COVER_DAYS * float(unit_price))


def fallback_unit_price(provider_code: str) -> float:
    """Stand-in MWK per unit when this meter has no priced recharge yet."""
    if "escom" in (provider_code or "").lower():
        return FALLBACK_MWK_PER_UNIT["electricity"]
    return FALLBACK_MWK_PER_UNIT["water"]


def unit_price_from_recharges(readings: list[dict]) -> Optional[float]:
    """MWK per unit from the newest recharge that stored both money and units."""
    recharges = [r for r in readings if (r.get("source") or "") == "recharge"]
    recharges.sort(key=lambda row: row.get("reading_date") or "", reverse=True)
    for row in recharges:
        units = float(row.get("last_recharge_amount") or 0)
        money = float(row.get("balance_amount") or 0)
        if units > 0 and money > 0:
            return money / units
    return None


def low_balance_purchase(
    meter_number: str,
    provider_code: str,
    daily_average: float,
    *,
    meter_mode: Optional[str] = None,
    unit_price: Optional[float] = None,
) -> dict:
    """Deep link into the existing buy flow.

    Prepaid includes a suggested amount (editable on the form). Postpaid links
    to bill payment and does not suggest an amount.
    """
    mode = resolve_meter_mode(provider_code, {"meter_mode": meter_mode} if meter_mode else None)
    amount = None
    if mode != "postpaid":
        price = unit_price if unit_price and unit_price > 0 else fallback_unit_price(provider_code)
        amount = suggest_topup_amount(daily_average, price)
    meter_q = quote(str(meter_number), safe="")
    provider_q = quote(str(provider_code), safe="")
    query = f"meter={meter_q}&provider={provider_q}"
    if amount:
        query += f"&amount={amount}"
    return {
        "url": f"/buy?{query}",
        "deep_link": f"myutilities://buy?{query}",
        "suggested_amount": amount,
        "buy_label": "Pay bill" if mode == "postpaid" else "Buy units",
    }


def _buy_fields(shortcut: dict) -> dict:
    return {
        "buy_url": shortcut["url"],
        "buy_deep_link": shortcut["deep_link"],
        "suggested_amount": shortcut["suggested_amount"],
        "buy_label": shortcut["buy_label"],
    }


def _scan_links(meter_number: str, provider_code: str) -> dict:
    meter_q = quote(str(meter_number), safe="")
    provider_q = quote(str(provider_code), safe="")
    return {
        "deep_link": f"myutilities://monitoring/scan?meter={meter_q}&provider={provider_q}",
        "url": f"/monitoring?scan=1&meter={meter_q}&provider={provider_q}",
    }


async def maybe_nudge_meter_scan(
    user_id: str,
    meter: dict,
    readings: list[dict],
    now: Optional[datetime] = None,
) -> Optional[dict]:
    """Send one scan reminder when a prepaid meter has gone too long without a real reading."""
    now = now or datetime.now(timezone.utc)
    meter_number = meter.get("meter_number")
    provider_code = meter.get("provider_code")
    if not meter_number or not provider_code:
        return None

    stamp = await db.meter_scan_nudges.find_one({
        "user_id": user_id,
        "meter_number": meter_number,
        "provider_code": provider_code,
    }, {"_id": 0})
    decision = scan_nudge_decision(
        meter_number=meter_number,
        provider_code=provider_code,
        meter_mode=meter.get("meter_mode"),
        readings=readings,
        now=now,
        last_nudged_at=_parse_iso((stamp or {}).get("last_nudged_at")),
    )
    if not decision:
        return None

    await db.meter_scan_nudges.update_one(
        {"user_id": user_id, "meter_number": meter_number, "provider_code": provider_code},
        {"$set": {
            "user_id": user_id,
            "meter_number": meter_number,
            "provider_code": provider_code,
            "last_nudged_at": now.isoformat(),
        }},
        upsert=True,
    )
    links = _scan_links(meter_number, provider_code)
    await create_and_deliver_notification(
        user_id=user_id,
        title=decision["title"],
        message=decision["message"],
        notification_type="meter_alert",
        data={
            "meter_number": meter_number,
            "provider_code": provider_code,
            "alert_type": "scan_nudge",
            "deep_link": links["deep_link"],
            "url": links["url"],
        },
    )
    logger.info("Scan nudge sent for meter %s (%s)", meter_number, provider_code)
    return decision


# ============== LIVE PROJECTION ==============

def project_meter(
    meter: dict,
    now: Optional[datetime] = None,
    real_readings: Optional[list[dict]] = None,
) -> dict:
    """Project a prepaid balance forward, or hold the last confirmed reading.

    Decay runs only for a prepaid meter with a positive rate and a reading
    newer than ``STALE_AFTER_DAYS``. Postpaid accounts and a missing rate
    keep the last confirmed balance still.

    ``is_estimate`` stays the projection flag. Freshness fields say when the
    last real reading was and how much to trust the number.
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

    freshness = describe_estimate(meter, real_readings, now, is_estimate=can_project)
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
        **freshness,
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
        rated = await _with_fresh_rate(raw, user_id)
        reals = await _sample_real_readings(user_id, raw["meter_number"], raw["provider_code"])
        projected = project_meter(rated, now, real_readings=reals)
        price = await _recent_unit_price(user_id, projected["meter_number"], projected["provider_code"])
        shortcut = low_balance_purchase(
            projected["meter_number"],
            projected["provider_code"],
            float(projected.get("daily_average") or 0),
            meter_mode=projected.get("meter_mode"),
            unit_price=price,
        )
        projected = {**projected, **_buy_fields(shortcut)}
        meters.append(projected)
        if not evaluate_alerts:
            continue
        shown = projected.get("projected_balance_units")
        if shown is not None:
            # A held balance (no rate, or a stale reading) only alerts when the
            # last confirmed reading itself is low — not because a bad rate
            # counted the meter down to zero.
            await check_meter_alerts(
                user_id,
                projected["meter_number"],
                shown,
                float(projected.get("daily_average") or 0) if projected.get("projection_active") else 0,
                provider_code=projected.get("provider_code"),
                meter_mode=projected.get("meter_mode"),
                unit_price=price,
                suggestion_daily_average=float(projected.get("daily_average") or 0),
            )
        nudge_rows = reals
        if not nudge_rows:
            oldest = await _oldest_reading(user_id, raw["meter_number"], raw["provider_code"])
            nudge_rows = [oldest] if oldest else []
        await maybe_nudge_meter_scan(user_id, projected, nudge_rows, now)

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
    acknowledge_anomaly: bool = False,
) -> dict:
    """Store a meter reading event and recompute consumption stats.

    A second save that still points at the same previous event is returned
    unchanged when the numbers match, and rejected when they do not.
    Readings that go the wrong way or imply implausible usage raise
    ``ReadingRejected`` unless the caller sets ``acknowledge_anomaly``.
    """
    if current_reading is None and balance_units is None:
        raise ValueError("current_reading or balance_units is required")

    for attempt in range(2):
        previous = await _latest_reading(user_id, meter_number, provider_code)
        mode = resolve_meter_mode(provider_code, previous)
        reading_value, balance_value = normalize_submitted_reading(
            previous, current_reading, balance_units, mode,
        )
        units_used, resolved_reading, resolved_balance = consumption_from_previous(
            previous, reading_value, balance_value, meter_mode=mode,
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
            if not _is_credit_source(clash.get("source")) and _same_observation(clash, resolved_reading, resolved_balance):
                return clash
            # A token credit landed first: measure this photo against the new balance.
            if _is_credit_source(clash.get("source")) and attempt == 0:
                continue
            raise ReadingConflict("Another reading was just saved for this meter. Refresh and try again.")

        history = await _recent_readings(user_id, meter_number, provider_code, days=30)
        rejected = rejection_for(
            assess_reading(
                previous,
                history,
                reading_value,
                balance_value,
                mode,
                datetime.now(timezone.utc),
            ),
            acknowledge_anomaly,
        )
        if rejected:
            raise ReadingRejected(
                rejected["message"],
                code=rejected["code"],
                can_override=bool(rejected["can_override"]),
            )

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
        doc.pop("sms_token", None)
        doc.pop("sms_purchase_date", None)

        daily_average = compute_daily_average(history + [doc])
        doc["daily_average"] = round(daily_average, 2)
        if resolved_balance is not None and daily_average > 0 and mode == "prepaid":
            doc["estimated_days_remaining"] = int(float(resolved_balance) / daily_average)

        await db.meter_readings.insert_one(doc)
        if mode == "prepaid":
            await check_meter_alerts(
                user_id,
                meter_number,
                resolved_balance or 0,
                daily_average,
                provider_code=provider_code,
                meter_mode=mode,
            )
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
    source: str = "recharge",
    sms_token: Optional[str] = None,
    sms_purchase_date: Optional[str] = None,
    purchased_at: Optional[str] = None,
) -> dict:
    """Credit purchased units onto the meter's live balance. Auto-enrolls the
    meter for monitoring if it isn't tracked yet.

    ``source`` is ``recharge`` for an in-app purchase and ``sms`` for an ESCOM
    token text bought elsewhere. Both add units. Neither is a real scan, so
    the scan-nudge clock stays on the last manual or OCR reading.
    """
    if source not in CREDIT_SOURCES:
        raise ValueError("source must be recharge or sms")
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
        last_recharge_date=purchased_at or now.isoformat(),
        last_recharge_amount=float(units),
        meter_mode=resolve_meter_mode(provider_code, previous),
        previous_event_id=previous.get("id") if previous else None,
        source=source,
        sms_token=sms_token,
        sms_purchase_date=sms_purchase_date,
    )
    doc = reading.model_dump()
    if source != "sms":
        doc.pop("sms_token", None)
        doc.pop("sms_purchase_date", None)
    if reference:
        doc["recharge_reference"] = reference

    daily_average = float(doc.get("daily_average") or 0)
    if daily_average > 0:
        doc["estimated_days_remaining"] = int(doc["balance_units"] / daily_average)

    await db.meter_readings.insert_one(doc)
    doc.pop("_id", None)
    logged_ref = reference or "-"
    if source == "sms" and sms_token:
        logged_ref = f"sms …{sms_token[-4:]}"
    logger.info(
        "Meter %s (%s) credited %.2f units from %s %s",
        meter_number, provider_code, float(units), source, logged_ref,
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

async def check_meter_alerts(
    user_id: str,
    meter_number: str,
    balance_units: float,
    daily_average: float,
    provider_code: Optional[str] = None,
    meter_mode: Optional[str] = None,
    unit_price: Optional[float] = None,
    suggestion_daily_average: Optional[float] = None,
):
    """Evaluate active alerts for a meter, honoring a cooldown between fires.

    A low-balance push also carries a buy link. Extra data fields are added
    beside the existing meter_number and alert_type. ``daily_average`` still
    drives the high-usage check; the suggestion can use a separate rate when
    the caller passes 0 so a held balance does not raise a high-usage alert.
    """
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

        data = {"meter_number": meter_number, "alert_type": alert["alert_type"]}
        if alert["alert_type"] == "low_balance":
            code = provider_code
            mode = meter_mode
            if not code:
                code, stored_mode = await _provider_for_meter(user_id, meter_number)
                mode = mode or stored_mode
            if code:
                price = unit_price
                if price is None:
                    price = await _recent_unit_price(user_id, meter_number, code)
                usage = daily_average if suggestion_daily_average is None else suggestion_daily_average
                shortcut = low_balance_purchase(
                    meter_number,
                    code,
                    usage,
                    meter_mode=mode,
                    unit_price=price,
                )
                data["provider_code"] = code
                data["url"] = shortcut["url"]
                data["deep_link"] = shortcut["deep_link"]
                data["buy_label"] = shortcut["buy_label"]
                if shortcut["suggested_amount"] is not None:
                    data["suggested_amount"] = shortcut["suggested_amount"]

        await create_and_deliver_notification(
            user_id=user_id,
            title=f"Meter Alert - {meter_number}",
            message=message,
            notification_type="meter_alert",
            data=data,
        )
        await db.meter_alerts.update_one(
            {"id": alert["id"]},
            {"$set": {"last_triggered": now.isoformat()}},
        )
