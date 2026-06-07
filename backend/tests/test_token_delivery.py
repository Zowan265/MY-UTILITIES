"""Token delivery and PayChangu wallet parsing tests."""
from services.paychangu_service import (
    _parse_wallet_balance_body,
    is_valid_utility_token,
    parse_bill_pay_response,
)


class TestUtilityTokenValidation:
    def test_valid_escom_token(self):
        assert is_valid_utility_token("4367 9123 1211 2710 4930")

    def test_rejects_short_token(self):
        assert not is_valid_utility_token("1234")

    def test_rejects_demo_placeholder(self):
        assert not is_valid_utility_token("demo-token-123456789012345")

    def test_rejects_none(self):
        assert not is_valid_utility_token(None)


class TestBillPayResponseParsing:
    def test_success_requires_valid_token(self):
        body = {
            "success": True,
            "status": "success",
            "data": {
                "receipt": {"Token": "1234"},
            },
        }
        parsed = parse_bill_pay_response(body)
        assert parsed["success"] is False
        assert parsed["token"] is None

    def test_parses_escom_receipt_token(self):
        body = {
            "status": "success",
            "data": {
                "receipt": {"Token": "4367 9123 1211 2710 4930 . Units: 7.0"},
            },
        }
        parsed = parse_bill_pay_response(body)
        assert parsed["success"] is True
        assert parsed["token"] == "43679123121127104930"
        assert parsed["token_units"] == 7.0


class TestWalletBalanceParsing:
    def test_parses_paychangu_status_success(self):
        body = {
            "status": "success",
            "message": "Wallet balances retrieved successfully",
            "data": {
                "environment": "live",
                "currency": "MWK",
                "main_balance": "32120",
                "collection_balance": 1040,
            },
        }
        parsed = _parse_wallet_balance_body(body, "MWK")
        assert parsed["success"] is True
        assert parsed["main_balance"] == 32120.0
        assert parsed["collection_balance"] == 1040.0
