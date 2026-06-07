"""
Unit tests for PayChangu live meter status parsing (Option A).
"""
import pytest

from services.paychangu_service import parse_validate_meter_status
from services.meter_live_provider import supports_live_sync


class TestParseValidateMeterStatus:
    def test_extracts_paychangu_escom_balance_field(self):
        """PayChangu ESCOM validate returns remaining kWh in data.balance."""
        body = {
            "valid": True,
            "data": {
                "details": "ROSE KACHAMA",
                "account": "37152840668",
                "balance": 10.7,
                "customer_name": "ROSE KACHAMA",
            },
        }
        result = parse_validate_meter_status(body)
        assert result["balance_units"] == 10.7
        assert result["customer_name"] == "ROSE KACHAMA"
        assert result["has_live_balance"] is True

    def test_extracts_customer_name_and_balance_units(self):
        body = {
            "valid": True,
            "message": "OK",
            "data": {
                "customer_name": "John Banda",
                "balance_units": 42.5,
                "amount_due": 0,
            },
        }
        result = parse_validate_meter_status(body)
        assert result["customer_name"] == "John Banda"
        assert result["balance_units"] == 42.5
        assert result["has_live_balance"] is True

    def test_extracts_nested_units_field(self):
        body = {
            "valid": True,
            "data": {
                "data": {
                    "details": "Jane Phiri",
                    "units": 18.0,
                }
            },
        }
        result = parse_validate_meter_status(body)
        assert result["customer_name"] == "Jane Phiri"
        assert result["balance_units"] == 18.0

    def test_extracts_postpaid_amount_due(self):
        body = {
            "valid": True,
            "data": {
                "account_name": "Corp Meter",
                "amount_due": 15500,
            },
        }
        result = parse_validate_meter_status(body)
        assert result["balance_amount"] == 15500
        assert result["has_live_balance"] is False

    def test_empty_body(self):
        result = parse_validate_meter_status({})
        assert result["has_live_balance"] is False
        assert result["valid"] is False


class TestLiveSyncProviders:
    def test_escom_supported(self):
        assert supports_live_sync("ESCOM") is True

    def test_water_boards_supported(self):
        assert supports_live_sync("LWB") is True
        assert supports_live_sync("DSTV") is False
