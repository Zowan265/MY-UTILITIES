"""Unit tests for platform payment limits."""
import pytest
from fastapi import HTTPException

from utils.amount_limits import (
    WALLET_MIN_AMOUNT,
    validate_wallet_amount,
    validate_provider_amount,
    platform_limits,
)


class TestWalletAmount:
    def test_rejects_zero(self):
        with pytest.raises(HTTPException) as exc:
            validate_wallet_amount(0)
        assert exc.value.status_code == 400

    def test_rejects_below_minimum(self):
        with pytest.raises(HTTPException) as exc:
            validate_wallet_amount(WALLET_MIN_AMOUNT - 1)
        assert "Minimum" in exc.value.detail

    def test_accepts_minimum(self):
        assert validate_wallet_amount(WALLET_MIN_AMOUNT) == WALLET_MIN_AMOUNT

    def test_rejects_above_platform_max(self):
        with pytest.raises(HTTPException) as exc:
            validate_wallet_amount(10_000_001)
        assert "Maximum" in exc.value.detail


class TestProviderAmount:
    def test_enforces_provider_min(self):
        provider = {"code": "ESCOM", "name": "ESCOM", "min_amount": 500, "max_amount": 500_000}
        with pytest.raises(HTTPException) as exc:
            validate_provider_amount(499, provider)
        assert "ESCOM" in exc.value.detail
        assert "500" in exc.value.detail

    def test_enforces_provider_max(self):
        provider = {"code": "DSTV", "name": "DStv", "min_amount": 1000, "max_amount": 50_000}
        with pytest.raises(HTTPException) as exc:
            validate_provider_amount(50_001, provider)
        assert "DStv" in exc.value.detail

    def test_accepts_in_range(self):
        provider = {"code": "GOTV", "min_amount": 500, "max_amount": 20_000}
        assert validate_provider_amount(5000, provider) == 5000

    def test_mra_allows_zero_minimum(self):
        provider = {"code": "MRA", "name": "MRA", "min_amount": 0, "max_amount": 10_000_000}
        assert validate_provider_amount(100, provider) == 100


class TestPlatformLimits:
    def test_platform_limits_payload(self):
        limits = platform_limits()
        assert limits["currency"] == "MWK"
        assert limits["wallet_min_amount"] == WALLET_MIN_AMOUNT
        assert "absolute_max_single" in limits
