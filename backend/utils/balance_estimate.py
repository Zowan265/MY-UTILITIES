"""
Pure prepaid balance estimation between physical meter check-ins.
Shared algorithm for backend, web, and Flutter clients.
"""
from datetime import datetime, timezone
from typing import Optional

DEFAULT_DAILY_USAGE = {
    "electricity": 8.0,
    "water": 1.5,
}

RECHARGE_THRESHOLD_UNITS = {
    "electricity": 15.0,
    "water": 2.0,
}


def parse_estimate_date(value: Optional[str]) -> Optional[datetime]:
    if not value:
        return None
    raw = str(value).strip()
    if not raw:
        return None
    try:
        if len(raw) == 10 and raw[4] == "-":
            parsed = datetime.strptime(raw, "%Y-%m-%d")
            return parsed.replace(tzinfo=timezone.utc)
        parsed = datetime.fromisoformat(raw.replace("Z", "+00:00"))
        if parsed.tzinfo is None:
            parsed = parsed.replace(tzinfo=timezone.utc)
        return parsed
    except (ValueError, TypeError):
        return None


def estimate_balance(
    last_reading: float,
    last_reading_date: str,
    tokens_bought: float,
    avg_daily_usage: float,
    *,
    reading_type: str = "electricity",
    as_of: Optional[datetime] = None,
) -> dict:
    """
    Estimate remaining prepaid units between physical meter check-ins.

    Formula: last_reading + tokens_bought - (avg_daily_usage * days_since_check_in)
    """
    check_in = parse_estimate_date(last_reading_date)
    if not check_in:
        check_in = datetime.now(timezone.utc)

    now = as_of or datetime.now(timezone.utc)
    if now.tzinfo is None:
        now = now.replace(tzinfo=timezone.utc)

    days_passed = max(0, (now.date() - check_in.date()).days)
    usage_rate = max(0.0, float(avg_daily_usage or 0))
    total_consumed = round(usage_rate * days_passed, 2)
    current_est = round(
        float(last_reading or 0) + float(tokens_bought or 0) - total_consumed,
        2,
    )
    current_est = max(0.0, current_est)

    threshold = RECHARGE_THRESHOLD_UNITS.get(reading_type, 15.0)
    needs_recharge = current_est <= threshold
    estimated_days_remaining = (
        int(current_est / usage_rate) if usage_rate > 0 and current_est > 0 else None
    )

    return {
        "estimated_balance_units": current_est,
        "days_since_check_in": days_passed,
        "units_consumed_since_check_in": total_consumed,
        "tokens_bought_since_check_in": round(float(tokens_bought or 0), 2),
        "avg_daily_usage": round(usage_rate, 2),
        "needs_recharge": needs_recharge,
        "recharge_threshold_units": threshold,
        "estimated_days_remaining": estimated_days_remaining,
        "last_check_in_date": check_in.date().isoformat(),
        "last_check_in_balance": round(float(last_reading or 0), 2),
    }
