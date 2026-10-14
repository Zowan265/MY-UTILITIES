"""
ESCOM prepaid token SMS import.

The message texts below are assumed formats. They are not copies of a live
ESCOM, Airtel Money, or TNM Mpamba gateway. They cover label, separator, and
date variations the parser is written to accept.
"""
import asyncio
from datetime import datetime, timezone

import pytest
from fastapi import HTTPException

from routes.monitoring import EscomSmsBatchImport, EscomSmsImport, import_escom_sms, import_escom_sms_batch
from services.escom_sms import (
    EscomSmsParseError,
    UnknownMeterError,
    import_escom_token_sms,
    parse_escom_token_sms,
)
from services.meter_engine import db as engine_db

# Assumed ESCOM direct receipt.
LABELED = """ESCOM Prepaid Electricity
Meter No: 37214589012
Token: 1234 5678 9012 3456 7890
Units: 45.60 kWh
Amount: MWK 10,000.00
Date: 14/10/2026 09:15
"""

# Assumed one-line mobile-money receipt.
COMPACT = (
    "ESCOM: Meter 04231234567 Token 4367-9123-1211-2710-4930 "
    "Units 7.0 kWh Amount MK 2,000 Date 14-Oct-2026 14:32"
)

# Assumed TNM Mpamba style, short year and a glued currency amount.
MPAMBA = """TNM Mpamba
ESCOM units purchase
Mtr: 14234567890
STS Token: 99887766554433221100
kWh: 12.75
Amt: MWK1500
14/10/26 08:04
"""

# Assumed verbose receipt with a spaced meter number.
VERBOSE = """Thank you for buying ESCOM prepaid.
Meter number : 04721 345 678
Your token is 1111-2222-3333-4444-5555.
Energy purchased 8.2KWH
You paid MK 1,500.00
on 14 October 2026 at 16:45
Ref: ABC123
"""

# Assumed ISO timestamp and a hash-style meter label.
ISO = """ESCOM token loaded
meter#37214589012
token 12345678901234567890
units:23.5kWh
amount mwk 5000
2026-10-14T08:04
"""


class _Cursor:
    def __init__(self, rows):
        self._rows = list(rows)

    def sort(self, field, direction):
        self._rows.sort(key=lambda row: row.get(field) or "", reverse=direction < 0)
        return self

    async def to_list(self, length=None):
        if length is None:
            return list(self._rows)
        return list(self._rows[:length])


class _Collection:
    def __init__(self):
        self.docs = []

    def _matches(self, doc, query):
        for key, expected in (query or {}).items():
            actual = doc.get(key)
            if isinstance(expected, dict):
                if "$gte" in expected and (actual is None or actual < expected["$gte"]):
                    return False
                if "$lte" in expected and (actual is None or actual > expected["$lte"]):
                    return False
                if "$in" in expected and actual not in expected["$in"]:
                    return False
            elif actual != expected:
                return False
        return True

    def find(self, query, projection=None):
        return _Cursor(doc for doc in self.docs if self._matches(doc, query))

    async def find_one(self, query, projection=None, **kwargs):
        rows = [doc for doc in self.docs if self._matches(doc, query)]
        sort = kwargs.get("sort")
        if sort:
            for field, direction in reversed(sort):
                rows.sort(key=lambda row: row.get(field) or "", reverse=direction < 0)
        return dict(rows[0]) if rows else None

    async def insert_one(self, document):
        self.docs.append(document)
        return document


class MemoryDB:
    def __init__(self):
        self.meter_readings = _Collection()
        self.saved_accounts = _Collection()
        self.meter_alerts = _Collection()
        self.providers = _Collection()


def _use_memory(monkeypatch) -> MemoryDB:
    memory = MemoryDB()
    monkeypatch.setattr("services.escom_sms.db", memory)
    monkeypatch.setattr("services.meter_engine.db", memory)
    assert engine_db is not memory
    return memory


def test_labeled_receipt_extracts_every_field():
    parsed = parse_escom_token_sms(LABELED)
    assert parsed.meter_number == "37214589012"
    assert parsed.token == "12345678901234567890"
    assert parsed.units_kwh == pytest.approx(45.60)
    assert parsed.amount_mwk == pytest.approx(10000)
    assert parsed.purchase_date == "2026-10-14"
    # 09:15 CAT is 07:15 UTC.
    assert parsed.purchased_at == datetime(2026, 10, 14, 7, 15, tzinfo=timezone.utc)


def test_format_variations_still_parse():
    compact = parse_escom_token_sms(COMPACT)
    assert compact.meter_number == "04231234567"
    assert compact.token == "43679123121127104930"
    assert compact.units_kwh == pytest.approx(7.0)
    assert compact.amount_mwk == pytest.approx(2000)
    assert compact.purchase_date == "2026-10-14"
    assert compact.purchased_at.hour == 12
    assert compact.purchased_at.minute == 32

    mpamba = parse_escom_token_sms(MPAMBA)
    assert mpamba.meter_number == "14234567890"
    assert mpamba.token == "99887766554433221100"
    assert mpamba.units_kwh == pytest.approx(12.75)
    assert mpamba.amount_mwk == pytest.approx(1500)
    assert mpamba.purchase_date == "2026-10-14"

    verbose = parse_escom_token_sms(VERBOSE)
    assert verbose.meter_number == "04721345678"
    assert verbose.token == "11112222333344445555"
    assert verbose.units_kwh == pytest.approx(8.2)
    assert verbose.amount_mwk == pytest.approx(1500)
    assert verbose.purchase_date == "2026-10-14"
    assert verbose.purchased_at.hour == 14
    assert verbose.purchased_at.minute == 45

    iso = parse_escom_token_sms(ISO)
    assert iso.meter_number == "37214589012"
    assert iso.token == "12345678901234567890"
    assert iso.units_kwh == pytest.approx(23.5)
    assert iso.amount_mwk == pytest.approx(5000)
    assert iso.purchase_date == "2026-10-14"


@pytest.mark.parametrize("text", [
    "",
    "Your LWB water bill of MK 3000 is due on 14/10/2026",
    "ESCOM maintenance tomorrow from 08:00",
    "ESCOM meter 37214589012 token 1234 5678 9012 3456 7890",
    "hello 1234",
    "ESCOM token 12345678901234567890 units 5 kWh amount MWK 1000",
])
def test_unparseable_texts_are_rejected(text):
    with pytest.raises(EscomSmsParseError):
        parse_escom_token_sms(text)


def test_import_adds_units_as_sms_without_moving_the_scan_clock(monkeypatch):
    memory = _use_memory(monkeypatch)
    memory.meter_readings.docs.append({
        "id": "scan-1",
        "user_id": "user-1",
        "meter_number": "37214589012",
        "provider_code": "ESCOM",
        "source": "ocr",
        "reading_date": "2026-08-01T00:00:00+00:00",
        "current_reading": 40.0,
        "balance_units": 40.0,
        "units_used": 4,
        "meter_mode": "prepaid",
    })

    result = asyncio.run(import_escom_token_sms("user-1", LABELED))

    assert result["duplicate"] is False
    reading = result["reading"]
    assert reading["source"] == "sms"
    assert reading["units_used"] == 0
    assert reading["balance_units"] == pytest.approx(85.60)
    assert reading["sms_token"] == "12345678901234567890"
    assert reading["sms_purchase_date"] == "2026-10-14"
    assert reading["last_recharge_amount"] == pytest.approx(45.60)
    # The photo from 1 Aug is still the real reading the nudge clock uses.
    from services.meter_engine import scan_nudge_decision
    decision = scan_nudge_decision(
        meter_number="37214589012",
        provider_code="ESCOM",
        meter_mode="prepaid",
        readings=memory.meter_readings.docs,
        now=datetime(2026, 10, 14, 12, tzinfo=timezone.utc),
    )
    assert decision is not None
    assert decision["days_since_real_reading"] > 3


def test_same_token_and_date_is_not_credited_twice(monkeypatch):
    memory = _use_memory(monkeypatch)
    memory.saved_accounts.docs.append({
        "user_id": "user-1",
        "provider_code": "ESCOM_PREPAID",
        "account_number": "04231234567",
    })

    first = asyncio.run(import_escom_token_sms("user-1", COMPACT))
    second = asyncio.run(import_escom_token_sms("user-1", COMPACT.replace("Amount MK 2,000", "Amount MK 9,000")))

    assert first["duplicate"] is False
    assert second["duplicate"] is True
    assert second["reading"]["id"] == first["reading"]["id"]
    credits = [doc for doc in memory.meter_readings.docs if doc.get("source") == "sms"]
    assert len(credits) == 1
    assert credits[0]["balance_units"] == pytest.approx(7.0)


def test_unknown_meter_is_a_clear_error(monkeypatch):
    _use_memory(monkeypatch)
    with pytest.raises(UnknownMeterError, match="not registered"):
        asyncio.run(import_escom_token_sms("user-1", LABELED))


def test_postpaid_account_does_not_match(monkeypatch):
    memory = _use_memory(monkeypatch)
    memory.saved_accounts.docs.append({
        "user_id": "user-1",
        "provider_code": "ESCOM_POSTPAID",
        "account_number": "37214589012",
    })
    with pytest.raises(UnknownMeterError):
        asyncio.run(import_escom_token_sms("user-1", LABELED))


def test_route_returns_404_and_422(monkeypatch):
    _use_memory(monkeypatch)
    user = {"id": "user-1"}

    with pytest.raises(HTTPException) as unparsed:
        asyncio.run(import_escom_sms(EscomSmsImport(text="not a token"), current_user=user))
    assert unparsed.value.status_code == 422

    with pytest.raises(HTTPException) as unknown:
        asyncio.run(import_escom_sms(EscomSmsImport(text=LABELED), current_user=user))
    assert unknown.value.status_code == 404
    assert "not registered" in unknown.value.detail


def test_batch_keeps_going_after_a_bad_message(monkeypatch):
    memory = _use_memory(monkeypatch)
    memory.saved_accounts.docs.append({
        "user_id": "user-1",
        "provider_code": "ESCOM",
        "account_number": "37214589012",
    })
    memory.saved_accounts.docs.append({
        "user_id": "user-1",
        "provider_code": "ESCOM",
        "account_number": "04231234567",
    })
    user = {"id": "user-1"}
    payload = EscomSmsBatchImport(messages=[LABELED, "ESCOM says hello", COMPACT, LABELED])

    body = asyncio.run(import_escom_sms_batch(payload, current_user=user))

    assert body["imported"] == 2
    assert body["duplicates"] == 1
    assert body["failed"] == 1
    assert body["results"][1]["success"] is False
    assert "Could not read" in body["results"][1]["error"]
    assert len([doc for doc in memory.meter_readings.docs if doc.get("source") == "sms"]) == 2


def test_batch_rejects_an_empty_list(monkeypatch):
    _use_memory(monkeypatch)
    with pytest.raises(HTTPException) as exc:
        asyncio.run(import_escom_sms_batch(EscomSmsBatchImport(messages=[]), current_user={"id": "user-1"}))
    assert exc.value.status_code == 422
