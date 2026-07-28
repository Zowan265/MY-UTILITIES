"""Refund customers when payment succeeded but utility delivery failed."""

from __future__ import annotations

import logging
import uuid
from datetime import datetime, timezone
from typing import Any, Optional

from services.paychangu_service import refund_to_original_payment_method
from services.push_service import create_and_deliver_notification
from utils.database import db

logger = logging.getLogger(__name__)

REFUNDABLE_STATUSES = ("fulfillment_failed", "processing", "paid_settling")

REFUND_METHOD_LABELS = {
    "wallet_credit": "SmartPay wallet",
    "mobile_money": "mobile money",
    "card": "card",
    "original_payment_method": "original payment method",
}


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


async def _credit_wallet_refund(
    tx: dict,
    *,
    total: float,
    source: str,
    admin_user_id: Optional[str] = None,
    note: Optional[str] = None,
) -> dict[str, Any]:
    tx_id = tx.get("id")
    reference = tx.get("reference")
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
            "payment could not be completed."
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

    return {
        "success": True,
        "refund_amount": total,
        "refund_method": "wallet_credit",
        "wallet_balance": new_balance,
        "message": f"MWK {total:,.0f} credited to your wallet",
    }


async def refund_failed_fulfillment(
    tx: dict,
    *,
    source: str = "user_request",
    admin_user_id: Optional[str] = None,
    note: Optional[str] = None,
    user: Optional[dict] = None,
) -> dict[str, Any]:
    """
    Refund a paid transaction when no utility token was issued.
    Wallet payments credit the in-app wallet; all other methods refund via PayChangu
    back to the customer's original payment method on request.
    """
    tx_id = tx.get("id")
    reference = tx.get("reference")

    if tx.get("refund_status") == "refunded" or tx.get("status") == "refunded":
        return {
            "success": True,
            "already_refunded": True,
            "refund_amount": tx.get("refund_amount"),
            "refund_method": tx.get("refund_method"),
            "message": "Payment was already refunded",
        }

    if tx.get("bill_fulfilled"):
        return {
            "success": False,
            "message": "Payment was already fulfilled — refund not available",
        }

    if tx.get("status") not in REFUNDABLE_STATUSES:
        return {
            "success": False,
            "message": f"Transaction status '{tx.get('status')}' is not eligible for refund",
        }

    payment_confirmed = bool(tx.get("payment_received_at")) or tx.get("status") in REFUNDABLE_STATUSES
    if not payment_confirmed:
        return {
            "success": False,
            "message": "Payment has not been confirmed yet",
        }

    total = _refund_total_mwk(tx)
    if total <= 0:
        return {"success": False, "message": "Invalid refund amount"}

    payment_method = tx.get("payment_method") or "paychangu_checkout"
    if payment_method == "wallet":
        return await _credit_wallet_refund(
            tx,
            total=total,
            source=source,
            admin_user_id=admin_user_id,
            note=note,
        )

    refund_ref = f"RF{reference or tx_id}"
    payout = await refund_to_original_payment_method(
        tx,
        amount=total,
        refund_ref=refund_ref,
        user=user,
    )
    if not payout.get("success"):
        return payout

    refund_channel = payout.get("refund_channel") or payout.get("channel") or "original_payment_method"
    refund_method = (
        "wallet_credit"
        if refund_channel == "wallet"
        else refund_channel
    )
    destination = REFUND_METHOD_LABELS.get(refund_method, "original payment method")

    now = datetime.now(timezone.utc).isoformat()
    refund_note = (
        (note or "").strip()
        or f"Refunded to {destination} — utility token was not delivered"
    )
    update = {
        "status": "refunded",
        "refund_status": "refunded",
        "refund_method": refund_method,
        "refund_amount": total,
        "refund_source": source,
        "refunded_at": now,
        "fulfillment_error": refund_note,
        "payment_settling": False,
        "bill_fulfilled": False,
    }
    if payout.get("paychangu_refund_ref"):
        update["paychangu_refund_ref"] = payout["paychangu_refund_ref"]
    if admin_user_id:
        update["refund_closed_by"] = admin_user_id
        update["refund_closed_at"] = now

    await db.transactions.update_one(
        {"id": tx_id},
        {"$set": update, "$unset": {"token": "", "token_units": ""}},
    )

    provider = tx.get("provider_code", "utility")
    await create_and_deliver_notification(
        user_id=tx["user_id"],
        title="Payment Refunded",
        message=(
            f"MWK {total:,.0f} is being returned to your {destination} after your "
            f"{provider} payment could not be completed."
        ),
        notification_type="payment_refunded",
        data={
            "transaction_id": tx_id,
            "reference": reference,
            "provider_code": provider,
            "refund_amount": total,
            "refund_method": refund_method,
            "refunded": True,
        },
    )

    logger.info(
        "Refunded %s MWK via %s for tx %s (source=%s)",
        total,
        refund_method,
        reference or tx_id,
        source,
    )
    return {
        "success": True,
        "refund_amount": total,
        "refund_method": refund_method,
        "message": payout.get("message") or f"MWK {total:,.0f} refunded to your {destination}",
    }
