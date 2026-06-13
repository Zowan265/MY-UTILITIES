"""
Unit tests for live prepaid balance estimation between physical check-ins.
"""
from datetime import datetime, timezone

import pytest

from utils.balance_estimate import estimate_balance


class TestEstimateBalance:
    def test_user_example_june_check_in(self):
        """50 kWh on June 1 + 100 kWh purchased at 8 kWh/day through June 13."""
        status = estimate_balance(
            last_reading=50.0,
            last_reading_date="2026-06-01",
            tokens_bought=100.0,
            avg_daily_usage=8.0,
            as_of=datetime(2026, 6, 13, tzinfo=timezone.utc),
        )
        assert status["days_since_check_in"] == 12
        assert status["units_consumed_since_check_in"] == 96.0
        assert status["estimated_balance_units"] == 54.0
        assert status["needs_recharge"] is False
        assert status["estimated_days_remaining"] == 6

    def test_clamps_negative_balance_to_zero(self):
        status = estimate_balance(
            last_reading=10.0,
            last_reading_date="2026-06-01",
            tokens_bought=0.0,
            avg_daily_usage=20.0,
            as_of=datetime(2026, 6, 11, tzinfo=timezone.utc),
        )
        assert status["estimated_balance_units"] == 0.0
        assert status["needs_recharge"] is True

    def test_flags_low_balance_at_threshold(self):
        status = estimate_balance(
            last_reading=20.0,
            last_reading_date="2026-06-10",
            tokens_bought=0.0,
            avg_daily_usage=1.0,
            as_of=datetime(2026, 6, 15, tzinfo=timezone.utc),
        )
        assert status["estimated_balance_units"] == 15.0
        assert status["needs_recharge"] is True

    def test_water_board_uses_lower_threshold(self):
        status = estimate_balance(
            last_reading=1.0,
            last_reading_date="2026-06-01",
            tokens_bought=5.0,
            avg_daily_usage=0.5,
            reading_type="water",
            as_of=datetime(2026, 6, 10, tzinfo=timezone.utc),
        )
        assert status["recharge_threshold_units"] == 2.0
        assert status["needs_recharge"] is True

    def test_same_day_check_in_no_consumption(self):
        status = estimate_balance(
            last_reading=50.0,
            last_reading_date="2026-06-13",
            tokens_bought=25.0,
            avg_daily_usage=8.0,
            as_of=datetime(2026, 6, 13, tzinfo=timezone.utc),
        )
        assert status["days_since_check_in"] == 0
        assert status["estimated_balance_units"] == 75.0
