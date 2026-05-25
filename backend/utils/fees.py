"""Platform fee helpers (shared by transactions and wallet)."""

PLATFORM_FEE_PERCENT = 4.0


def calculate_platform_fee(amount: float) -> float:
    return round(amount * (PLATFORM_FEE_PERCENT / 100), 2)


def calculate_total_with_fee(amount: float) -> float:
    return round(amount + calculate_platform_fee(amount), 2)
