from datetime import datetime, timezone

import pytest

from services.meter_engine import (
    assess_reading,
    compute_daily_average,
    consumption_from_previous,
    describe_estimate,
    fallback_unit_price,
    low_balance_purchase,
    normalize_submitted_reading,
    project_meter,
    reading_age_phrase,
    rejection_for,
    round_topup_amount,
    scan_nudge_decision,
    suggest_topup_amount,
    unit_price_from_recharges,
)

# Monday 20:19 and Thursday 19:00 in CAT (UTC+2), as reported by the user.
MONDAY = "2026-08-24T18:19:00+00:00"
THURSDAY = "2026-08-27T17:00:00+00:00"


def test_prepaid_drop_is_consumption():
    prev = {"current_reading": 160.28, "balance_units": 160.28}
    used, reading, balance = consumption_from_previous(prev, 128.95, 128.95)
    assert used == pytest.approx(31.33)
    assert reading == pytest.approx(128.95)
    assert balance == pytest.approx(128.95)


def test_prepaid_drop_when_only_reading_field_is_filled():
    prev = {"current_reading": 160.28, "balance_units": None}
    used, reading, balance = consumption_from_previous(prev, 128.95, None)
    assert used == pytest.approx(31.33)
    assert reading == pytest.approx(128.95)
    assert balance == pytest.approx(128.95)


def test_prepaid_rise_is_top_up_not_usage():
    prev = {"current_reading": 128.95, "balance_units": 128.95}
    used, reading, balance = consumption_from_previous(prev, 200.0, None)
    assert used == 0.0
    assert reading == pytest.approx(200.0)
    assert balance == pytest.approx(200.0)


def test_true_register_advance_still_counts():
    prev = {"current_reading": 12450.0, "balance_units": 80.0}
    used, reading, balance = consumption_from_previous(prev, 12480.5, 70.0)
    assert used == pytest.approx(30.5)
    assert reading == pytest.approx(12480.5)
    assert balance == pytest.approx(70.0)


def test_first_prepaid_reading_copies_to_balance():
    used, reading, balance = consumption_from_previous(None, 160.28, None)
    assert used == 0.0
    assert reading == pytest.approx(160.28)
    assert balance == pytest.approx(160.28)


def test_daily_average_from_monday_thursday_readings():
    seed = {
        "reading_date": "2026-08-01T00:00:00+00:00",
        "current_reading": 0,
        "balance_units": 0,
        "units_used": 0,
        "source": "manual",
    }
    monday = {
        "reading_date": MONDAY,
        "current_reading": 160.28,
        "balance_units": 160.28,
        "units_used": 0,
    }
    thursday = {
        "reading_date": THURSDAY,
        "current_reading": 128.95,
        "balance_units": 128.95,
        "units_used": 31.33,
    }
    avg = compute_daily_average([seed, monday, thursday])
    # 31.33 units over 70h 41m = 2.94514 days → 10.64 units/day
    assert avg == pytest.approx(10.64, abs=0.01)


def test_seed_only_has_no_rate():
    seed = {
        "reading_date": MONDAY,
        "current_reading": 0,
        "balance_units": 0,
        "units_used": 0,
    }
    first = {
        "reading_date": THURSDAY,
        "current_reading": 160.28,
        "balance_units": 160.28,
        "units_used": 0,
    }
    assert compute_daily_average([seed, first]) == 0.0


def test_scan_after_recharge_uses_credited_balance():
    """Token credit leaves the old LCD in current_reading and lifts balance_units."""
    prev = {"current_reading": 128.0, "balance_units": 200.0, "source": "recharge"}
    used, reading, balance = consumption_from_previous(prev, 100.0, 100.0)
    assert used == pytest.approx(100.0)
    assert reading == pytest.approx(100.0)
    assert balance == pytest.approx(100.0)


def test_balance_only_confirm_does_not_invent_a_register():
    prev = {"current_reading": 128.0, "balance_units": 200.0, "source": "recharge"}
    used, reading, balance = consumption_from_previous(prev, None, 100.0)
    assert used == pytest.approx(100.0)
    assert balance == pytest.approx(100.0)
    assert reading == pytest.approx(100.0)


def test_register_drop_is_not_consumption():
    prev = {"current_reading": 12450.0, "balance_units": 80.0}
    used, reading, balance = consumption_from_previous(prev, 100.0, None)
    assert used == 0.0
    assert reading == pytest.approx(100.0)
    assert balance is None


def test_postpaid_does_not_keep_a_prepaid_balance():
    prev = {"current_reading": 1000.0, "balance_units": None, "meter_mode": "postpaid"}
    used, reading, balance = consumption_from_previous(prev, 1040.0, 20.0, meter_mode="postpaid")
    assert used == pytest.approx(40.0)
    assert reading == pytest.approx(1040.0)
    assert balance is None


def test_short_interval_does_not_set_a_rate():
    start = "2026-08-24T18:19:00+00:00"
    five_min = "2026-08-24T18:24:00+00:00"
    readings = [
        {"reading_date": start, "current_reading": 160.0, "balance_units": 160.0, "units_used": 0},
        {"reading_date": five_min, "current_reading": 16.0, "balance_units": 16.0, "units_used": 144.0},
    ]
    assert compute_daily_average(readings) == 0.0


def test_quiet_days_stay_in_the_rate_span():
    readings = [
        {"reading_date": "2026-08-01T00:00:00+00:00", "units_used": 0, "current_reading": 100, "balance_units": 100},
        {"reading_date": "2026-08-02T00:00:00+00:00", "units_used": 0, "source": "recharge", "current_reading": 100, "balance_units": 180},
        {"reading_date": "2026-08-03T00:00:00+00:00", "units_used": 10, "current_reading": 170, "balance_units": 170},
    ]
    # 10 units across 2 calendar days, including the quiet recharge day.
    assert compute_daily_average(readings) == pytest.approx(5.0)


def test_outlier_interval_is_dropped():
    readings = [
        {"reading_date": "2026-08-01T00:00:00+00:00", "units_used": 0, "current_reading": 1, "balance_units": 1},
        {"reading_date": "2026-08-02T00:00:00+00:00", "units_used": 10, "current_reading": 2, "balance_units": 2},
        {"reading_date": "2026-08-03T00:00:00+00:00", "units_used": 10, "current_reading": 3, "balance_units": 3},
        {"reading_date": "2026-08-04T00:00:00+00:00", "units_used": 500, "current_reading": 4, "balance_units": 4},
    ]
    # Span is 3 days. The 500-unit day is above 3× the lower median (10).
    assert compute_daily_average(readings) == pytest.approx(20 / 3, abs=0.01)


def test_stale_prepaid_balance_does_not_decay():
    meter = {
        "provider_code": "ESCOM_PREPAID",
        "meter_mode": "prepaid",
        "balance_units": 80.0,
        "daily_average": 10.0,
        "reading_date": "2026-01-01T00:00:00+00:00",
        "current_reading": 80.0,
    }
    projected = project_meter(meter, now=datetime(2026, 8, 1, tzinfo=timezone.utc))
    assert projected["projection_active"] is False
    assert projected["is_estimate"] is False
    assert projected["projected_balance_units"] == pytest.approx(80.0)


def test_postpaid_projection_stays_still():
    meter = {
        "provider_code": "LWB",
        "balance_units": 40.0,
        "daily_average": 12.0,
        "reading_date": "2026-08-20T00:00:00+00:00",
        "current_reading": 900.0,
    }
    projected = project_meter(meter, now=datetime(2026, 8, 21, tzinfo=timezone.utc))
    assert projected["meter_mode"] == "postpaid"
    assert projected["projection_active"] is False
    assert projected["usage_per_hour"] == 0
    assert projected["projected_balance_units"] == pytest.approx(40.0)
    assert projected["is_estimate"] is False
    assert "Last reading" in projected["estimate_label"]


def _at(iso: str) -> datetime:
    return datetime.fromisoformat(iso)


def test_normal_prepaid_drop_is_accepted():
    previous = {
        "current_reading": 160.28,
        "balance_units": 160.28,
        "reading_date": MONDAY,
        "source": "manual",
    }
    result = assess_reading(previous, [previous], 128.95, 128.95, "prepaid", _at(THURSDAY))
    assert result["ok"] is True


def test_register_moving_backwards_is_flagged():
    previous = {
        "current_reading": 12450.0,
        "balance_units": 80.0,
        "reading_date": MONDAY,
        "source": "ocr",
    }
    result = assess_reading(previous, [previous], 12000.0, 70.0, "prepaid", _at(THURSDAY))
    assert result["ok"] is False
    assert result["code"] == "wrong_direction"
    assert result["can_override"] is True
    assert "12450.00" in result["message"]
    assert rejection_for(result, acknowledge_anomaly=False) == result
    assert rejection_for(result, acknowledge_anomaly=True) is None


def test_negative_reading_cannot_be_overridden():
    result = assess_reading(None, [], -5, None, "prepaid", _at(THURSDAY))
    assert result["code"] == "invalid"
    assert result["can_override"] is False
    assert rejection_for(result, acknowledge_anomaly=True) == result


def test_implausible_spike_is_flagged():
    previous = {
        "current_reading": 160.0,
        "balance_units": 160.0,
        "reading_date": MONDAY,
        "source": "manual",
    }
    one_hour_later = "2026-08-24T19:19:00+00:00"
    result = assess_reading(previous, [previous], 16.0, 16.0, "prepaid", _at(one_hour_later))
    assert result["ok"] is False
    assert result["code"] == "implausible_usage"
    assert "Check the number" in result["message"]


def test_unexplained_balance_jump_is_flagged():
    previous = {
        "current_reading": 40.0,
        "balance_units": 40.0,
        "reading_date": MONDAY,
        "source": "manual",
    }
    result = assess_reading(previous, [previous], 400.0, 400.0, "prepaid", _at(THURSDAY))
    assert result["code"] == "implausible_usage"
    assert "without a recharge" in result["message"]


def test_prepaid_lcd_does_not_reset_a_stored_register():
    previous = {"current_reading": 12450.0, "balance_units": 80.0, "source": "ocr"}
    reading, balance = normalize_submitted_reading(previous, 128.95, 128.95, "prepaid")
    assert reading == pytest.approx(12450.0)
    assert balance == pytest.approx(128.95)
    result = assess_reading(previous, [previous], reading, balance, "prepaid", _at(THURSDAY))
    assert result["ok"] is True


def test_estimate_label_names_the_last_real_reading():
    now = datetime(2026, 8, 5, tzinfo=timezone.utc)
    older = {
        "id": "old",
        "source": "manual",
        "reading_date": "2026-07-20T00:00:00+00:00",
        "current_reading": 140.0,
        "balance_units": 140.0,
        "units_used": 0,
    }
    latest = {
        "id": "new",
        "source": "ocr",
        "reading_date": "2026-08-01T00:00:00+00:00",
        "current_reading": 80.0,
        "balance_units": 80.0,
        "units_used": 10,
    }
    recharge = {
        "id": "topup",
        "source": "recharge",
        "reading_date": "2026-08-04T00:00:00+00:00",
        "current_reading": 80.0,
        "balance_units": 180.0,
        "units_used": 0,
    }
    described = describe_estimate(recharge, [older, latest, recharge], now, is_estimate=True)
    assert described["real_reading_count"] == 2
    assert described["days_since_real_reading"] == pytest.approx(4.0, abs=0.1)
    assert described["estimate_label"].startswith("Estimated, last reading 4 days ago")
    assert described["estimate_confidence_level"] in ("low", "medium")
    assert described["last_real_reading_at"].startswith("2026-08-01")
    # A recharge today must not masquerade as a fresh meter observation.
    assert "today" not in described["estimate_label"]


def test_confidence_decays_with_age_and_thin_history():
    fresh = {
        "source": "ocr",
        "reading_date": "2026-08-05T00:00:00+00:00",
        "current_reading": 50.0,
        "balance_units": 50.0,
        "units_used": 0,
    }
    now = datetime(2026, 8, 5, tzinfo=timezone.utc)
    one = describe_estimate(fresh, [fresh], now, is_estimate=True)
    many = describe_estimate(
        fresh,
        [dict(fresh, id=str(i)) for i in range(3)],
        now,
        is_estimate=True,
    )
    aged = describe_estimate(
        {**fresh, "reading_date": "2026-07-01T00:00:00+00:00"},
        [{**fresh, "reading_date": "2026-07-01T00:00:00+00:00"}],
        now,
        is_estimate=True,
    )
    assert many["estimate_confidence"] > one["estimate_confidence"]
    assert aged["estimate_confidence"] < one["estimate_confidence"]
    assert aged["estimate_confidence_level"] == "low"
    assert aged["estimate_label"].startswith("Estimated, last reading")
    assert reading_age_phrase(4) == "4 days ago"


def test_projected_meter_keeps_estimate_flag_and_adds_freshness():
    meter = {
        "id": "m1",
        "provider_code": "ESCOM_PREPAID",
        "meter_mode": "prepaid",
        "balance_units": 80.0,
        "daily_average": 10.0,
        "reading_date": "2026-08-01T00:00:00+00:00",
        "current_reading": 80.0,
        "source": "ocr",
        "units_used": 10,
    }
    older = {
        "id": "m0",
        "source": "manual",
        "reading_date": "2026-07-28T00:00:00+00:00",
        "current_reading": 110.0,
        "balance_units": 110.0,
        "units_used": 0,
    }
    projected = project_meter(
        meter,
        now=datetime(2026, 8, 5, tzinfo=timezone.utc),
        real_readings=[older, meter],
    )
    assert projected["is_estimate"] is True
    assert projected["projection_active"] is True
    assert "Estimated, last reading 4 days ago" in projected["estimate_label"]
    assert projected["real_reading_count"] == 2


def test_scan_nudge_after_three_quiet_days():
    now = datetime(2026, 8, 10, tzinfo=timezone.utc)
    readings = [{
        "source": "ocr",
        "reading_date": "2026-08-06T00:00:00+00:00",
        "current_reading": 40.0,
        "balance_units": 40.0,
        "units_used": 5,
    }]
    decision = scan_nudge_decision(
        meter_number="372819",
        provider_code="ESCOM_PREPAID",
        meter_mode="prepaid",
        readings=readings,
        now=now,
    )
    assert decision is not None
    assert decision["days_since_real_reading"] == 4
    assert "372819" in decision["message"]
    assert "Scan" in decision["title"]


def test_scan_nudge_respects_cooldown_and_recent_scans():
    now = datetime(2026, 8, 10, tzinfo=timezone.utc)
    readings = [{
        "source": "manual",
        "reading_date": "2026-08-09T00:00:00+00:00",
        "current_reading": 40.0,
        "balance_units": 40.0,
        "units_used": 1,
    }]
    assert scan_nudge_decision(
        meter_number="1",
        provider_code="ESCOM_PREPAID",
        meter_mode="prepaid",
        readings=readings,
        now=now,
    ) is None
    stale = [{
        "source": "ocr",
        "reading_date": "2026-08-01T00:00:00+00:00",
        "current_reading": 40.0,
        "balance_units": 40.0,
        "units_used": 1,
    }]
    assert scan_nudge_decision(
        meter_number="1",
        provider_code="ESCOM_PREPAID",
        meter_mode="prepaid",
        readings=stale,
        now=now,
        last_nudged_at=datetime(2026, 8, 10, 6, tzinfo=timezone.utc),
    ) is None


def test_sms_credit_does_not_reset_the_scan_clock():
    now = datetime(2026, 8, 10, tzinfo=timezone.utc)
    readings = [
        {
            "source": "ocr",
            "reading_date": "2026-08-01T00:00:00+00:00",
            "current_reading": 20.0,
            "balance_units": 20.0,
            "units_used": 4,
        },
        {
            "source": "sms",
            "reading_date": "2026-08-09T12:00:00+00:00",
            "current_reading": 20.0,
            "balance_units": 80.0,
            "units_used": 0,
        },
    ]
    decision = scan_nudge_decision(
        meter_number="99",
        provider_code="ESCOM_PREPAID",
        meter_mode="prepaid",
        readings=readings,
        now=now,
    )
    assert decision is not None
    assert decision["days_since_real_reading"] >= 3


def test_recharge_does_not_reset_the_scan_clock():
    now = datetime(2026, 8, 10, tzinfo=timezone.utc)
    readings = [
        {
            "source": "ocr",
            "reading_date": "2026-08-01T00:00:00+00:00",
            "current_reading": 20.0,
            "balance_units": 20.0,
            "units_used": 4,
        },
        {
            "source": "recharge",
            "reading_date": "2026-08-09T12:00:00+00:00",
            "current_reading": 20.0,
            "balance_units": 80.0,
            "units_used": 0,
        },
    ]
    decision = scan_nudge_decision(
        meter_number="99",
        provider_code="ESCOM_PREPAID",
        meter_mode="prepaid",
        readings=readings,
        now=now,
    )
    assert decision is not None
    assert decision["days_since_real_reading"] >= 3


def test_postpaid_accounts_are_not_nudged():
    now = datetime(2026, 8, 20, tzinfo=timezone.utc)
    old = [{
        "source": "manual",
        "reading_date": "2026-07-01T00:00:00+00:00",
        "current_reading": 1000.0,
        "balance_units": None,
        "units_used": 10,
    }]
    assert scan_nudge_decision(
        meter_number="55",
        provider_code="LWB",
        meter_mode=None,
        readings=old,
        now=now,
    ) is None
    assert scan_nudge_decision(
        meter_number="55",
        provider_code="ESCOM_PREPAID",
        meter_mode="postpaid",
        readings=old,
        now=now,
    ) is None


def test_enrollment_without_a_scan_starts_the_nudge_clock():
    now = datetime(2026, 8, 10, tzinfo=timezone.utc)
    seed = [{
        "source": "manual",
        "reading_date": "2026-08-06T00:00:00+00:00",
        "current_reading": 0,
        "balance_units": 0,
        "units_used": 0,
    }]
    decision = scan_nudge_decision(
        meter_number="12",
        provider_code="ESCOM_PREPAID",
        meter_mode="prepaid",
        readings=seed,
        now=now,
    )
    assert decision is not None
    assert decision["days_since_real_reading"] == 4


def test_suggested_amount_covers_about_seven_days_and_rounds_up():
    # 4 units/day * 7 * 88.78 MWK = 2485.84 → next 500.
    assert suggest_topup_amount(4, 88.78) == 2500
    # An exact step stays put.
    assert suggest_topup_amount(5, 100) == 3500
    assert round_topup_amount(10000) == 10000
    assert suggest_topup_amount(0, 90) is None
    assert suggest_topup_amount(4, 0) is None


def test_unit_price_comes_from_the_newest_priced_recharge():
    readings = [
        {"source": "recharge", "reading_date": "2026-08-01T00:00:00+00:00", "balance_amount": 2000, "last_recharge_amount": 40},
        {"source": "ocr", "reading_date": "2026-08-02T00:00:00+00:00", "balance_amount": 9000, "last_recharge_amount": 10},
        {"source": "recharge", "reading_date": "2026-08-03T00:00:00+00:00", "balance_amount": 5000, "last_recharge_amount": 50},
    ]
    assert unit_price_from_recharges(readings) == pytest.approx(100)
    assert unit_price_from_recharges([]) is None


def test_prepaid_low_balance_link_prefills_meter_provider_and_amount():
    link = low_balance_purchase(
        "3728 19",
        "ESCOM_PREPAID",
        8,
        meter_mode="prepaid",
        unit_price=100,
    )
    assert link["buy_label"] == "Buy units"
    assert link["suggested_amount"] == 6000
    assert link["url"] == "/buy?meter=3728%2019&provider=ESCOM_PREPAID&amount=6000"
    assert link["deep_link"] == "myutilities://buy?meter=3728%2019&provider=ESCOM_PREPAID&amount=6000"
    # No priced recharge: fall back to the electricity stand-in (MWK 90/unit).
    fallback = low_balance_purchase("12", "ESCOM", 10, unit_price=None)
    assert fallback["suggested_amount"] == suggest_topup_amount(10, fallback_unit_price("ESCOM"))
    assert "amount=" in fallback["url"]


def test_prepaid_without_a_usage_rate_omits_the_amount():
    link = low_balance_purchase("12", "ESCOM_PREPAID", 0, meter_mode="prepaid", unit_price=100)
    assert link["suggested_amount"] is None
    assert link["url"] == "/buy?meter=12&provider=ESCOM_PREPAID"
    assert "amount" not in link["deep_link"]


def test_postpaid_low_balance_links_to_bill_payment_without_an_amount():
    link = low_balance_purchase(
        "ACC-9",
        "LWB",
        3,
        unit_price=450,
    )
    assert link["buy_label"] == "Pay bill"
    assert link["suggested_amount"] is None
    assert link["url"] == "/buy?meter=ACC-9&provider=LWB"
    assert "amount" not in link["url"]
    assert link["deep_link"] == "myutilities://buy?meter=ACC-9&provider=LWB"

    explicit = low_balance_purchase(
        "99",
        "ESCOM_POSTPAID",
        12,
        meter_mode="postpaid",
        unit_price=90,
    )
    assert explicit["suggested_amount"] is None
    assert explicit["buy_label"] == "Pay bill"
    assert "amount" not in explicit["deep_link"]
