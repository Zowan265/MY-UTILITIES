"""Unit tests for emergency credit checkout math."""
from utils.fees import calculate_platform_fee, calculate_total_with_fee


def test_checkout_with_credit_fee_on_combined_base():
    utility = 15000.0
    credit = 5000.0
    base = utility + credit
    fee = calculate_platform_fee(base)
    total = calculate_total_with_fee(base)
    assert base == 20000.0
    assert fee == 800.0
    assert total == 20800.0


def test_checkout_without_credit():
    utility = 10000.0
    fee = calculate_platform_fee(utility)
    total = calculate_total_with_fee(utility)
    assert fee == 400.0
    assert total == 10400.0
