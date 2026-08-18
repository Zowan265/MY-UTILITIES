"""
Centralized payment amount validation.

Enforces platform floors/ceilings, per-provider limits, and per-user
security settings. All money-moving routes should call these helpers so
clients cannot bypass limits by crafting API requests.
"""
from __future__ import annotations

from datetime import datetime, timezone
from typing import Optional

from fastapi import HTTPException

from utils.config import SESSION_INACTIVITY_TIMEOUT_MINUTES
from utils.database import db

# Platform-wide limits (MWK)
WALLET_MIN_AMOUNT = 100
ABSOLUTE_MAX_SINGLE = 10_000_000
DEFAULT_PROVIDER_MIN = 100
DEFAULT_PROVIDER_MAX = 1_000_000

# Default user security ceilings (overridden per user in security_settings)
DEFAULT_MAX_SINGLE = 100_000
DEFAULT_MAX_DAILY = 500_000
DEFAULT_MAX_DAILY_TRANSACTIONS = 10


def platform_limits() -> dict:
    """Public limits payload for web/mobile clients."""
    return {
        "currency": "MWK",
        "wallet_min_amount": WALLET_MIN_AMOUNT,
        "absolute_max_single": ABSOLUTE_MAX_SINGLE,
        "default_provider_min": DEFAULT_PROVIDER_MIN,
        "default_provider_max": DEFAULT_PROVIDER_MAX,
        "default_max_single_transaction": DEFAULT_MAX_SINGLE,
        "default_max_daily_transaction": DEFAULT_MAX_DAILY,
        "default_max_daily_transactions": DEFAULT_MAX_DAILY_TRANSACTIONS,
        "session_inactivity_timeout_minutes": SESSION_INACTIVITY_TIMEOUT_MINUTES,
    }


def _ensure_positive(amount: float) -> float:
    if amount is None or amount <= 0:
        raise HTTPException(status_code=400, detail="Amount must be greater than zero")
    return float(amount)


def validate_wallet_amount(amount: float) -> float:
    """Top-up, P2P transfer, and other wallet-only operations (no provider)."""
    amount = _ensure_positive(amount)
    if amount < WALLET_MIN_AMOUNT:
        raise HTTPException(
            status_code=400,
            detail=f"Minimum amount is MWK {WALLET_MIN_AMOUNT:,}",
        )
    if amount > ABSOLUTE_MAX_SINGLE:
        raise HTTPException(
            status_code=400,
            detail=f"Maximum amount is MWK {ABSOLUTE_MAX_SINGLE:,}",
        )
    return amount


def validate_provider_amount(amount: float, provider: dict) -> float:
    """Bill payment amount against provider min/max from the providers collection."""
    amount = _ensure_positive(amount)
    min_amt = float(provider.get("min_amount", DEFAULT_PROVIDER_MIN))
    max_amt = float(provider.get("max_amount", DEFAULT_PROVIDER_MAX))
    label = provider.get("name") or provider.get("code") or "provider"

    if amount < min_amt:
        raise HTTPException(
            status_code=400,
            detail=f"Minimum amount for {label} is MWK {min_amt:,.0f}",
        )
    if amount > max_amt:
        raise HTTPException(
            status_code=400,
            detail=f"Maximum amount for {label} is MWK {max_amt:,.0f}",
        )
    if amount > ABSOLUTE_MAX_SINGLE:
        raise HTTPException(
            status_code=400,
            detail=f"Amount exceeds platform maximum of MWK {ABSOLUTE_MAX_SINGLE:,}",
        )
    return amount


async def _today_success_totals(user_id: str) -> tuple[float, int]:
    """Sum and count successful utility payments for the current UTC day."""
    today_start = datetime.now(timezone.utc).replace(
        hour=0, minute=0, second=0, microsecond=0
    )
    since = today_start.isoformat()

    amount_pipeline = [
        {
            "$match": {
                "user_id": user_id,
                "status": "success",
                "created_at": {"$gte": since},
            }
        },
        {"$group": {"_id": None, "total": {"$sum": "$amount"}}},
    ]
    amount_result = await db.transactions.aggregate(amount_pipeline).to_list(1)
    today_total = float(amount_result[0]["total"]) if amount_result else 0.0

    count = await db.transactions.count_documents(
        {"user_id": user_id, "status": "success", "created_at": {"$gte": since}}
    )
    return today_total, count


async def enforce_user_transaction_limits(user_id: str, amount: float) -> None:
    """
    Per-user single/daily amount caps and daily transaction count.
    Raises HTTPException when a payment would exceed configured limits.
    """
    from routes.security import get_fraud_protection_settings, get_security_settings

    amount = _ensure_positive(amount)
    settings = await get_security_settings(user_id)
    fraud = await get_fraud_protection_settings(user_id)

    max_single = float(settings.get("max_single_transaction", DEFAULT_MAX_SINGLE))
    max_daily = float(settings.get("max_daily_transaction", DEFAULT_MAX_DAILY))
    max_daily_amount = float(fraud.get("max_daily_amount", DEFAULT_MAX_DAILY))
    max_daily_txns = int(fraud.get("max_daily_transactions", DEFAULT_MAX_DAILY_TRANSACTIONS))

    effective_single_cap = min(max_single, ABSOLUTE_MAX_SINGLE)
    effective_daily_cap = min(max_daily, max_daily_amount, ABSOLUTE_MAX_SINGLE)

    if amount > effective_single_cap:
        raise HTTPException(
            status_code=400,
            detail=f"Exceeds your single transaction limit of MWK {effective_single_cap:,.0f}",
        )

    today_total, today_count = await _today_success_totals(user_id)

    if today_total + amount > effective_daily_cap:
        raise HTTPException(
            status_code=400,
            detail=f"Would exceed your daily limit of MWK {effective_daily_cap:,.0f}",
        )

    if today_count >= max_daily_txns:
        raise HTTPException(
            status_code=400,
            detail=f"Daily transaction limit reached ({max_daily_txns} payments per day)",
        )


async def validate_payment_amount(
    user_id: str,
    amount: float,
    provider_code: Optional[str] = None,
) -> float:
    """
    Full validation for bill payments (checkout or wallet pay).
    Provider limits + user security limits.
    """
    amount = _ensure_positive(amount)

    if provider_code:
        provider = await db.providers.find_one({"code": provider_code}, {"_id": 0})
        if not provider:
            raise HTTPException(status_code=400, detail="Invalid provider")
        validate_provider_amount(amount, provider)
    else:
        validate_wallet_amount(amount)

    await enforce_user_transaction_limits(user_id, amount)
    return amount


async def validate_scheduled_amount(
    user_id: str,
    amount: float,
    provider_code: str,
) -> float:
    """Scheduled/auto-pay amounts: provider bounds + user limits."""
    return await validate_payment_amount(user_id, amount, provider_code)
