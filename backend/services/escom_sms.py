"""
ESCOM prepaid token SMS import.

Parses a purchase text into meter number, STS token, kWh, MWK amount, and
date, then credits the units onto a meter the user has already registered.
The resulting MeterReading uses source ``sms``, which the meter engine treats
like a recharge: units are added, and the scan-nudge clock is left alone.

The sample messages in tests are assumed formats. They are not captured from
a live ESCOM or mobile-money gateway.
"""
from __future__ import annotations

import logging
import re
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from typing import Optional
from zoneinfo import ZoneInfo

from services.meter_engine import project_live, record_recharge
from utils.database import db
from utils.field_encryption import decrypt_value

logger = logging.getLogger(__name__)

MAX_BATCH = 30
MAX_TEXT_CHARS = 4000

try:
    CAT = ZoneInfo("Africa/Blantyre")
except Exception:
    CAT = timezone(timedelta(hours=2))

_MONTHS = {
    "jan": 1, "january": 1,
    "feb": 2, "february": 2,
    "mar": 3, "march": 3,
    "apr": 4, "april": 4,
    "may": 5,
    "jun": 6, "june": 6,
    "jul": 7, "july": 7,
    "aug": 8, "august": 8,
    "sep": 9, "sept": 9, "september": 9,
    "oct": 10, "october": 10,
    "nov": 11, "november": 11,
    "dec": 12, "december": 12,
}

_METER_LABEL = re.compile(
    r"(?i)\b(?:meter(?:\s*(?:no|number|num)\.?)?|mtr)\b\s*[:#.\-]?\s*"
)
_TOKEN_LABELED = re.compile(
    r"(?i)\b(?:sts\s+)?token\b\s*(?:is\s+)?[:#.\-]?\s*((?:\d{4}[\s\-]+){4}\d{4}|\d{20})"
)
_TOKEN_GROUPED = re.compile(r"(?<!\d)(?:\d{4}[\s\-]+){4}\d{4}(?!\d)")
_TOKEN_PLAIN = re.compile(r"(?<!\d)\d{20}(?!\d)")
# Stay on one line so "units purchase" does not swallow the meter number below it.
_UNITS_LABELED = re.compile(
    r"(?i)\b(?:units|energy|kwh)\b(?:[ \t]+[a-z]+){0,3}[ \t]*[:#.\-]?[ \t]*"
    r"(\d{1,6}(?:[.,]\d+)?)(?:[ \t]*kwh)?"
)
_UNITS_SUFFIX = re.compile(r"(?i)(\d{1,6}(?:[.,]\d+)?)\s*kwh\b")
_AMOUNT_LABELED = re.compile(
    r"(?i)\b(?:amount|amt|paid|total|cost)\b\s*[:#.\-]?\s*(?:mwk|mk)?\s*"
    r"(\d{1,3}(?:[,\s]\d{3})+|\d+)(?:\.(\d{1,2}))?"
)
_AMOUNT_CURRENCY = re.compile(
    r"(?i)\b(?:mwk|mk)\s*(\d{1,3}(?:[,\s]\d{3})+|\d+)(?:\.(\d{1,2}))?"
)
_ISO_DATE = re.compile(
    r"\b(\d{4})-(\d{2})-(\d{2})(?:[T\s](\d{1,2}):(\d{2}))?"
)
_DMY_DATE = re.compile(
    r"\b(\d{1,2})[\/\-.](\d{1,2})[\/\-.](\d{2,4})(?:\s+(\d{1,2}):(\d{2}))?"
)
_DMON_DATE = re.compile(
    r"(?i)\b(\d{1,2})[\s\-]+(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|"
    r"jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|"
    r"nov(?:ember)?|dec(?:ember)?)[\s\-]+(\d{4})"
    r"(?:(?:\s+at\s+|\s+)(\d{1,2}):(\d{2}))?"
)
_UNPARSEABLE = (
    "Could not read an ESCOM token purchase from that text. "
    "Paste the full message, including the meter number, token, units, amount, and date."
)


class EscomSmsParseError(ValueError):
    """The text is not a readable ESCOM prepaid token purchase."""


class UnknownMeterError(Exception):
    """The SMS meter is not one this user has registered."""

    def __init__(self, meter_number: str):
        self.meter_number = meter_number
        super().__init__(
            f"Meter {meter_number} is not registered on your account. "
            "Add this ESCOM meter before importing a token SMS."
        )


@dataclass(frozen=True)
class EscomTokenPurchase:
    meter_number: str
    token: str
    units_kwh: float
    amount_mwk: float
    purchased_at: datetime
    purchase_date: str

    def as_dict(self) -> dict:
        return {
            "meter_number": self.meter_number,
            "token": self.token,
            "units_kwh": self.units_kwh,
            "amount_mwk": self.amount_mwk,
            "purchased_at": self.purchased_at.isoformat(),
            "purchase_date": self.purchase_date,
        }


def _digits(value: str) -> str:
    return re.sub(r"\D", "", value or "")


def _is_escom_prepaid(provider_code: str) -> bool:
    code = (provider_code or "").upper().replace("-", "_")
    if "POSTPAID" in code:
        return False
    return code in {"ESCOM", "ESCOM_PREPAID"} or code.startswith("ESCOM")


def _parse_number(raw: str) -> Optional[float]:
    text = (raw or "").strip().replace(" ", "")
    if not text:
        return None
    if re.fullmatch(r"\d{1,3}(,\d{3})+(\.\d+)?", text):
        text = text.replace(",", "")
    elif text.count(",") == 1 and "." not in text:
        text = text.replace(",", ".")
    else:
        text = text.replace(",", "")
    try:
        return float(text)
    except ValueError:
        return None


def _money_from_match(match: re.Match) -> Optional[float]:
    whole = match.group(1).replace(" ", "").replace(",", "")
    frac = match.group(2)
    raw = f"{whole}.{frac}" if frac else whole
    try:
        value = float(raw)
    except ValueError:
        return None
    if value <= 0 or value > 10_000_000:
        return None
    return round(value, 2)


def _parse_meter(text: str) -> Optional[str]:
    label = _METER_LABEL.search(text)
    if not label:
        return None
    groups = re.findall(r"\d+", text[label.end(): label.end() + 48])
    digits = ""
    for group in groups:
        if len(digits) >= 8 and len(digits + group) > 13:
            break
        if len(digits) >= 11 and len(group) == 4:
            break
        digits += group
        if len(digits) >= 11:
            break
    if 8 <= len(digits) <= 13:
        return digits
    return None


def _parse_token(text: str) -> Optional[str]:
    labeled = _TOKEN_LABELED.search(text)
    raw = labeled.group(1) if labeled else None
    if raw is None:
        grouped = _TOKEN_GROUPED.search(text)
        raw = grouped.group(0) if grouped else None
    if raw is None:
        plain = _TOKEN_PLAIN.search(text)
        raw = plain.group(0) if plain else None
    if not raw:
        return None
    digits = _digits(raw)
    if len(digits) != 20:
        return None
    return digits


def _parse_units(text: str) -> Optional[float]:
    match = _UNITS_LABELED.search(text) or _UNITS_SUFFIX.search(text)
    if not match:
        return None
    value = _parse_number(match.group(1))
    if value is None or value <= 0 or value > 100_000:
        return None
    return round(value, 2)


def _parse_amount(text: str) -> Optional[float]:
    match = _AMOUNT_LABELED.search(text) or _AMOUNT_CURRENCY.search(text)
    if not match:
        return None
    return _money_from_match(match)


def _as_local(year: int, month: int, day: int, hour: int, minute: int) -> Optional[datetime]:
    if year < 100:
        year += 2000
    try:
        return datetime(year, month, day, hour, minute, tzinfo=CAT)
    except ValueError:
        return None


def _date_candidates(text: str) -> list[tuple[int, datetime]]:
    found: list[tuple[int, datetime]] = []
    for match in _ISO_DATE.finditer(text):
        hour = int(match.group(4) or 0)
        minute = int(match.group(5) or 0)
        parsed = _as_local(int(match.group(1)), int(match.group(2)), int(match.group(3)), hour, minute)
        if parsed:
            found.append((match.start(), parsed))
    for match in _DMON_DATE.finditer(text):
        month = _MONTHS.get(match.group(2).lower())
        if not month:
            continue
        hour = int(match.group(4) or 0)
        minute = int(match.group(5) or 0)
        parsed = _as_local(int(match.group(3)), month, int(match.group(1)), hour, minute)
        if parsed:
            found.append((match.start(), parsed))
    for match in _DMY_DATE.finditer(text):
        # A month-name date also contains digits that this pattern can clip.
        if any(start <= match.start() < start + 8 for start, _ in found):
            continue
        day = int(match.group(1))
        month = int(match.group(2))
        if day > 12 and month <= 12:
            pass
        elif month > 12 and day <= 12:
            day, month = month, day
        hour = int(match.group(4) or 0)
        minute = int(match.group(5) or 0)
        parsed = _as_local(int(match.group(3)), month, day, hour, minute)
        if parsed:
            found.append((match.start(), parsed))
    return found


def _parse_when(text: str) -> Optional[datetime]:
    found = _date_candidates(text)
    if not found:
        return None
    hints = [m.start() for m in re.finditer(r"(?i)\b(?:date|dated|on|txn)\b", text)]
    if hints:
        def rank(item: tuple[int, datetime]) -> tuple[int, int]:
            start, _ = item
            after = [h for h in hints if h <= start]
            distance = start - after[-1] if after else 10_000 + start
            return (distance, start)
        found.sort(key=rank)
    return found[0][1]


def parse_escom_token_sms(text: str) -> EscomTokenPurchase:
    """Extract a prepaid token purchase. Raises EscomSmsParseError otherwise."""
    raw = (text or "").strip()
    if not raw or len(raw) > MAX_TEXT_CHARS or "escom" not in raw.lower():
        raise EscomSmsParseError(_UNPARSEABLE)

    meter_number = _parse_meter(raw)
    token = _parse_token(raw)
    units = _parse_units(raw)
    amount = _parse_amount(raw)
    when = _parse_when(raw)
    if not meter_number or not token or units is None or amount is None or when is None:
        raise EscomSmsParseError(_UNPARSEABLE)

    purchase_date = when.strftime("%Y-%m-%d")
    return EscomTokenPurchase(
        meter_number=meter_number,
        token=token,
        units_kwh=units,
        amount_mwk=amount,
        purchased_at=when.astimezone(timezone.utc),
        purchase_date=purchase_date,
    )


async def match_registered_meter(user_id: str, meter_digits: str) -> Optional[dict]:
    """Return the user's saved or monitored ESCOM prepaid meter, if they have it."""
    reading_hit = None
    rows = await db.meter_readings.find({"user_id": user_id}, {"_id": 0}).to_list(500)
    seen = set()
    for row in rows:
        number = row.get("meter_number") or ""
        code = row.get("provider_code") or ""
        key = (_digits(number), code.upper())
        if key in seen or key[0] != meter_digits or not _is_escom_prepaid(code):
            continue
        seen.add(key)
        reading_hit = {"meter_number": number, "provider_code": code}
        break
    if reading_hit:
        return reading_hit

    accounts = await db.saved_accounts.find({"user_id": user_id}, {"_id": 0}).to_list(200)
    for account in accounts:
        plain = decrypt_value(account.get("account_number") or "") or ""
        code = account.get("provider_code") or ""
        if _digits(plain) != meter_digits or not _is_escom_prepaid(code):
            continue
        return {"meter_number": plain or meter_digits, "provider_code": code}
    return None


async def _find_duplicate(user_id: str, token: str, purchase_date: str) -> Optional[dict]:
    return await db.meter_readings.find_one(
        {
            "user_id": user_id,
            "source": "sms",
            "sms_token": token,
            "sms_purchase_date": purchase_date,
        },
        {"_id": 0},
    )


async def import_escom_token_sms(user_id: str, text: str) -> dict:
    """Parse one SMS and credit the matched meter. Duplicate token/date is a no-op."""
    parsed = parse_escom_token_sms(text)
    meter = await match_registered_meter(user_id, parsed.meter_number)
    if not meter:
        raise UnknownMeterError(parsed.meter_number)

    existing = await _find_duplicate(user_id, parsed.token, parsed.purchase_date)
    if existing:
        existing.pop("_id", None)
        return {
            "success": True,
            "duplicate": True,
            "parsed": parsed.as_dict(),
            "reading": existing,
            "live": await project_live(existing),
        }

    reading = await record_recharge(
        user_id=user_id,
        meter_number=meter["meter_number"],
        provider_code=meter["provider_code"],
        units=parsed.units_kwh,
        amount=parsed.amount_mwk,
        reference=parsed.token,
        source="sms",
        sms_token=parsed.token,
        sms_purchase_date=parsed.purchase_date,
        purchased_at=parsed.purchased_at.isoformat(),
    )
    logger.info(
        "Imported ESCOM SMS for meter %s (%.2f kWh)",
        meter["meter_number"],
        parsed.units_kwh,
    )
    return {
        "success": True,
        "duplicate": False,
        "parsed": parsed.as_dict(),
        "reading": reading,
        "live": await project_live(reading),
    }


async def import_escom_token_sms_batch(user_id: str, messages: list[str]) -> dict:
    """Import each message on its own. One bad text does not drop the rest."""
    if not messages or len(messages) > MAX_BATCH:
        raise EscomSmsParseError(
            f"Send between 1 and {MAX_BATCH} ESCOM token messages."
        )
    results = []
    imported = 0
    duplicates = 0
    failed = 0
    for text in messages:
        try:
            item = await import_escom_token_sms(user_id, text)
        except (EscomSmsParseError, UnknownMeterError) as exc:
            failed += 1
            results.append({"success": False, "error": str(exc)})
            continue
        if item.get("duplicate"):
            duplicates += 1
        else:
            imported += 1
        results.append(item)
    return {
        "results": results,
        "imported": imported,
        "duplicates": duplicates,
        "failed": failed,
    }
