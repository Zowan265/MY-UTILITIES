from datetime import datetime, timezone

import pytest

from services.meter_engine import compute_daily_average, consumption_from_previous, project_meter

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
