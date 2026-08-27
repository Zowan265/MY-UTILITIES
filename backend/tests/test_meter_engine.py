import pytest

from services.meter_engine import compute_daily_average, consumption_from_previous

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
