"""Refund customers when payment succeeded but utility delivery failed."""

from __future__ import annotations

import logging
import uuid
from datetime import datetime, timezone
from typing import Any, Optional

from services.push_service import create_and_deliver_notification
from utils.database import db

logger = logging.getLogger(__name__)

REFUNDABLE_STATUSES = ("fulfillment_failed", "processing", "paid_settling")


def _refund_total_mwk(tx: dict) -> float:
    amount = float(tx.get("amount") or 0)
    fee = float(tx.get("fee") or 0)
    total = tx.get("total")
    if total is not None:
        return round(float(total), 2)
    return round(amount + fee, 2)


async def _get_or_create_wallet(user_id: str) -> dict:
    wallet = await db.wallets.find_one({"user_id": user_id}, {"_id": 0})
    if wallet:
        return wallet
    wallet = {
        "id": str(uuid.uuid4()),
        "user_id": user_id,
        "balance": 0.0,
        "currency": "MWK",
        "auto_topup_enabled": False,
        "auto_topup_threshold": 1000,
        "auto_topup_amount": 5000,
        "created_at": datetime.now(timezone.utc).isoformat(),
        "updated_at": datetime.now(timezone.utc).isoformat(),
    }
    await db.wallets.insert_one(wallet)
    wallet.pop("_id", None)
    return wallet


async def _add_wallet_transaction(
    user_id: str,
    txn_type: str,
    amount: float,
    description: str,
    reference: str | None = None,
    fee: float = 0,
) -> None:
    txn = {
        "id": str(uuid.uuid4()),
        "user_id": user_id,
        "type": txn_type,
        "amount": amount,
        "fee": fee,
        "description": description,
        "reference": reference,
        "created_at": datetime.now(timezone.utc).isoformat(),
    }
    await db.wallet_transactions.insert_one(txn)


async def refund_failed_fulfillment(
    tx: dict,
    *,
    source: str = "user_request",
    admin_user_id: Optional[str] = None,
    note: Optional[str] = None,
) -> dict[str, Any]:
    """
    Credit the customer's wallet when they paid but no utility token was issued.
    Idempotent — safe to call more than once for the same transaction.
    """
    tx_id = tx.get("id")
    reference = tx.get("reference")

    if tx.get("refund_status") == "refunded" or tx.get("status") == "refunded":
        return {
            "success": True,
            "already_refunded": True,
            "refund_amount": tx.get("refund_amount"),
            "message": "Payment was already refunded to your wallet",
        }

    if tx.get("bill_fulfilled") and tx.get("token"):
        return {
            "success": False,
            "message": "A utility token was already issued — refund not available",
        }

    if tx.get("status") not in REFUNDABLE_STATUSES:
        return {
            "success": False,
            "message": f"Transaction status '{tx.get('status')}' is not eligible for refund",
        }

    if tx.get("payment_method") == "wallet":
        return {
            "success": False,
            "message": "Wallet payments are refunded automatically when delivery fails",
        }

    payment_confirmed = bool(tx.get("payment_received_at")) or tx.get("status") in (
        "fulfillment_failed",
        "processing",
        "paid_settling",
    )
    if not payment_confirmed:
        return {
            "success": False,
            "message": "Payment has not been confirmed yet",
        }

    total = _refund_total_mwk(tx)
    if total <= 0:
        return {"success": False, "message": "Invalid refund amount"}

    user_id = tx["user_id"]
    await _get_or_create_wallet(user_id)
    new_balance = await db.atomic_balance_delta("wallets", user_id, total)
    if new_balance is None:
        return {"success": False, "message": "Could not credit wallet balance"}

    refund_ref = f"RF{reference or tx_id}"
    await _add_wallet_transaction(
        user_id,
        "credit",
        total,
        f"Refund: {tx.get('provider_code', 'utility')} payment — token not delivered",
        refund_ref,
        0,
    )

    now = datetime.now(timezone.utc).isoformat()
    refund_note = (note or "").strip() or "Refunded to wallet — utility token was not delivered"
    update = {
        "status": "refunded",
        "refund_status": "refunded",
        "refund_method": "wallet_credit",
        "refund_amount": total,
        "refund_source": source,
        "refunded_at": now,
        "fulfillment_error": refund_note,
        "payment_settling": False,
        "bill_fulfilled": False,
    }
    if admin_user_id:
        update["refund_closed_by"] = admin_user_id
        update["refund_closed_at"] = now

    await db.transactions.update_one(
        {"id": tx_id},
        {"$set": update, "$unset": {"token": "", "token_units": ""}},
    )

    provider = tx.get("provider_code", "utility")
    await create_and_deliver_notification(
        user_id=user_id,
        title="Payment Refunded",
        message=(
            f"MWK {total:,.0f} was credited to your wallet after your {provider} "
            "payment could not be completed. Use Wallet to pay again or withdraw later."
        ),
        notification_type="payment_refunded",
        data={
            "transaction_id": tx_id,
            "reference": reference,
            "provider_code": provider,
            "refund_amount": total,
            "wallet_balance": new_balance,
            "refunded": True,
        },
    )

    logger.info(
        "Refunded %s MWK to wallet for tx %s (source=%s)",
        total,
        reference or tx_id,
        source,
    )
    return {
        "success": True,
        "refund_amount": total,
        "wallet_balance": new_balance,
        "message": f"MWK {total:,.0f} credited to your wallet",
    }
