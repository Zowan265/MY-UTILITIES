"""
Transaction Routes
"""
import json
import os
import uuid
import logging
import httpx
from datetime import datetime, timezone, timedelta
from typing import List, Optional
from fastapi import APIRouter, HTTPException, Depends, Request, Query, BackgroundTasks
from fastapi.responses import HTMLResponse

from models.schemas import Transaction, TransactionCreate
from utils.database import db
from utils.auth import get_current_user
from utils.fees import calculate_platform_fee, calculate_total_with_fee
from utils.field_encryption import decrypt_value
from services.paychangu_service import verify_payment_by_tx_ref, fulfill_utility_purchase
from utils.config import (
    PAYMENT_TIMEOUT_MINUTES,
    PAYCHANGU_SECRET_KEY,
    PAYCHANGU_BASE_URL,
    PAYCHANGU_WEBHOOK_SECRET,
    DEMO_MODE,
    IS_PRODUCTION,
    FRONTEND_URL,
    BACKEND_URL,
    SITE_DISPLAY_NAME,
    BUSINESS_EMAIL,
)
from utils.paychangu_webhook import (
    verify_signature,
    parse_payment_status,
    map_paychangu_status,
)
from utils.transaction_crypto import (
    decrypt_transaction_for_api,
    decrypt_transactions_list,
    prepare_transaction_for_storage,
    sanitize_transaction_for_api,
)
from utils.field_encryption import encrypt_value, decrypt_value
from utils.meter_monitoring import on_utility_payment_success
from services.emergency_credit_service import (
    compute_checkout_with_credit,
    apply_credit_repayment,
)

logger = logging.getLogger(__name__)
router = APIRouter(tags=["Transactions"])


async def save_meter_number(user_id: str, transaction: dict, provider: dict = None):
    """Auto-save meter number after successful payment if not already saved"""
    plain_account = decrypt_value(transaction.get("account_number", ""))
    enc_account = encrypt_value(plain_account)
    existing = await db.saved_accounts.find_one({
        "user_id": user_id,
        "provider_code": transaction["provider_code"],
        "$or": [
            {"account_number": plain_account},
            {"account_number": enc_account},
        ],
    })
    
    if existing:
        logger.info(f"Meter {plain_account} already saved for user {user_id}")
        return None
    
    saved_account = {
        "id": str(uuid.uuid4()),
        "user_id": user_id,
        "provider_code": transaction["provider_code"],
        "account_number": encrypt_value(plain_account),
        "nickname": f"{transaction['provider_code']} - {plain_account[-4:]}",
        "location": transaction.get("location"),
        "created_at": datetime.now(timezone.utc).isoformat(),
        "auto_saved": True
    }
    await db.saved_accounts.insert_one(saved_account)
    logger.info(f"Meter {plain_account} auto-saved for user {user_id}")
    return saved_account


async def create_notification(user_id: str, title: str, message: str, notification_type: str, data: dict = None):
    """Create a notification for a user"""
    notification = {
        "id": str(uuid.uuid4()),
        "user_id": user_id,
        "title": title,
        "message": message,
        "type": notification_type,
        "data": data or {},
        "is_read": False,
        "created_at": datetime.now(timezone.utc).isoformat()
    }
    await db.notifications.insert_one(notification)
    return notification


async def _run_bill_fulfillment(
    tx: dict,
    *,
    wait_for_settlement: bool = True,
) -> dict:
    """Pay utility via PayChangu bills/pay and return real provider token."""
    if tx.get("is_org_bulk"):
        from services.org_payment_service import fulfill_organization_bulk_payment
        return await fulfill_organization_bulk_payment(
            tx,
            wait_for_settlement=wait_for_settlement,
        )

    if tx.get("is_landlord_bulk"):
        from services.landlord_payment_service import fulfill_landlord_bulk_payment
        return await fulfill_landlord_bulk_payment(
            tx,
            wait_for_settlement=wait_for_settlement,
        )

    if tx.get("bill_fulfilled") and tx.get("token"):
        return {"success": True, "token": tx["token"], "token_units": tx.get("token_units")}

    user = await db.users.find_one({"id": tx["user_id"]}, {"_id": 0})
    customer_name = (tx.get("customer_name") or "").strip() or (user or {}).get("full_name")
    account = decrypt_value(tx.get("account_number", ""))

    return await fulfill_utility_purchase(
        provider_code=tx["provider_code"],
        account_number=account,
        amount=float(tx["amount"]),
        reference=tx["reference"],
        customer_name=customer_name,
        wait_for_settlement=wait_for_settlement,
    )


async def _apply_fulfillment_result(tx: dict, fulfillment: dict) -> str:
    """Persist bill pay outcome (token or fulfillment error) on the transaction."""
    reference = tx.get("reference")

    if tx.get("is_org_bulk") or tx.get("is_landlord_bulk"):
        if fulfillment.get("success") and fulfillment.get("bulk_tokens"):
            logger.info("Bulk transaction %s fulfilled", reference)
            return "success"
        err_msg = fulfillment.get("message", "Bulk bill fulfillment failed")
        settling = fulfillment.get("settling", False)
        new_status = "processing" if settling else "fulfillment_failed"
        if not settling:
            await db.transactions.update_one(
                {"reference": reference},
                {"$set": {"status": new_status, "fulfillment_error": err_msg}},
            )
        return new_status

    provider = await db.providers.find_one({"code": tx["provider_code"]}, {"_id": 0})

    if fulfillment.get("success") and fulfillment.get("token"):
        token = fulfillment["token"]
        token_units = fulfillment.get("token_units")
        success_update = {
            "status": "success",
            "token": token,
            "token_units": token_units,
            "bill_fulfilled": True,
            "fulfillment_error": None,
            "payment_settling": False,
            "completed_at": datetime.now(timezone.utc).isoformat(),
        }
        if provider and provider.get("type") == "tv":
            success_update["expires_at"] = (
                datetime.now(timezone.utc) + timedelta(days=30)
            ).isoformat()

        await db.transactions.update_one({"reference": reference}, {"$set": success_update})
        await save_meter_number(tx["user_id"], tx, provider)
        await on_utility_payment_success(
            {**tx, "token_units": token_units},
            token_units=token_units,
        )
        await create_notification(
            user_id=tx["user_id"],
            title="Token Ready",
            message=f"Your {tx['provider_code']} token is ready. Token: {token[:12]}...",
            notification_type="payment_success",
            data={
                "transaction_id": tx["id"],
                "provider_code": tx["provider_code"],
                "amount": tx["amount"],
                "token": token,
            },
        )
        from services.whatsapp_service import notify_whatsapp_payment_success
        await notify_whatsapp_payment_success({**tx, **success_update})
        logger.info("Transaction %s fulfilled with provider token", reference)
        return "success"

    err_msg = fulfillment.get("message", "Bill fulfillment failed")
    settling = fulfillment.get("settling", False)
    new_status = "processing" if settling else "fulfillment_failed"
    await db.transactions.update_one(
        {"reference": reference},
        {
            "$set": {
                "status": new_status,
                "fulfillment_error": err_msg,
                "bill_fulfilled": False,
                "payment_settling": settling,
            }
        },
    )
    await create_notification(
        user_id=tx["user_id"],
        title="Token Pending" if settling else "Token Delivery Failed",
        message=(
            f"Payment received for {tx['provider_code']} (MWK {tx['amount']:,.0f} + fee). "
            f"{'Payment confirmed. Issuing your utility token once PayChangu wallet is ready for bill pay…' if settling else err_msg}"
        ),
        notification_type="fulfillment_failed",
        data={"transaction_id": tx["id"], "reference": reference},
    )
    logger.error("Transaction %s fulfillment: %s", reference, err_msg)
    return new_status


async def _background_fulfill_transaction(transaction_id: str) -> None:
    """Retry bill pay with full settlement waits (runs after browser redirect)."""
    tx = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
    if not tx or tx.get("bill_fulfilled"):
        return
    if tx.get("status") not in ("processing", "fulfillment_failed", "paid_settling"):
        return
    fulfillment = await _run_bill_fulfillment(tx, wait_for_settlement=True)
    await _apply_fulfillment_result(tx, fulfillment)


async def _apply_payment_status_update(
    tx: dict,
    paychangu_status: str,
    *,
    defer_fulfillment: bool = False,
    wait_for_settlement: bool = True,
) -> str:
    """Update local transaction from PayChangu status (webhook, return URL, or verify API)."""
    new_status = map_paychangu_status(paychangu_status)
    reference = tx.get("reference")

    if new_status == tx.get("status") and new_status != "success":
        return new_status
    if new_status == "success" and tx.get("bill_fulfilled"):
        return tx.get("status", "success")

    update_data = {"status": new_status, "paychangu_status": paychangu_status}

    if new_status == "success":
        update_data["status"] = "processing"
        update_data["payment_received_at"] = datetime.now(timezone.utc).isoformat()
        update_data["settlement_status"] = "not_settled"
        await db.transactions.update_one({"reference": reference}, {"$set": update_data})

        # Repay outstanding line of credit first (deducted from this checkout)
        credit_repayment = float(tx.get("credit_repayment") or 0)
        if credit_repayment > 0 and tx.get("credit_id"):
            repay_result = await apply_credit_repayment(
                user_id=tx["user_id"],
                credit_id=tx["credit_id"],
                amount=credit_repayment,
                source_transaction_id=tx["id"],
                source_reference=reference,
            )
            await db.transactions.update_one(
                {"reference": reference},
                {"$set": {
                    "credit_repayment_applied": repay_result.get("amount_applied", 0),
                    "credit_repayment_status": repay_result.get("status"),
                }},
            )

        if defer_fulfillment:
            return "processing"

        fulfillment = await _run_bill_fulfillment(
            tx,
            wait_for_settlement=wait_for_settlement,
        )
        return await _apply_fulfillment_result(tx, fulfillment)
    elif new_status == "failed":
        await create_notification(
            user_id=tx["user_id"],
            title="Payment Failed",
            message=f"Your {tx['provider_code']} payment of MWK {tx['amount']:,.0f} failed. Please try again.",
            notification_type="payment_failed",
            data={
                "transaction_id": tx["id"],
                "provider_code": tx["provider_code"],
                "amount": tx["amount"],
            },
        )
        from services.whatsapp_service import notify_whatsapp_payment_failed
        await notify_whatsapp_payment_failed(tx, reason="Payment failed")

    await db.transactions.update_one({"reference": reference}, {"$set": update_data})
    logger.info(
        "Transaction %s synced from PayChangu: %s -> %s",
        reference,
        tx.get("status"),
        new_status,
    )
    return new_status


async def _sync_pending_from_paychangu(
    tx: dict,
    *,
    quick: bool = False,
    defer_fulfillment: bool = False,
) -> dict:
    """Sync payment status and retry bill fulfillment when needed."""
    status = tx.get("status")
    wait = not quick

    if status in ("fulfillment_failed", "processing", "paid_settling") and tx.get("reference"):
        fulfillment = await _run_bill_fulfillment(tx, wait_for_settlement=wait)
        await _apply_fulfillment_result(tx, fulfillment)
        return await db.transactions.find_one({"id": tx["id"]}, {"_id": 0}) or tx

    if status not in ("pending", "processing"):
        return tx
    if DEMO_MODE or not PAYCHANGU_SECRET_KEY:
        return tx

    reference = tx.get("reference")
    if not reference:
        return tx

    verification = await verify_payment_by_tx_ref(reference)
    if not verification.get("success"):
        logger.info(
            "PayChangu verify skipped/failed for %s: %s",
            reference,
            verification.get("message"),
        )
        return tx

    from services.settlement_service import persist_paychangu_payment_details

    if verification.get("raw"):
        await persist_paychangu_payment_details(reference, verification["raw"])

    paychangu_status = verification.get("paychangu_status", "pending")
    await _apply_payment_status_update(
        tx,
        paychangu_status,
        defer_fulfillment=defer_fulfillment,
        wait_for_settlement=wait,
    )
    return await db.transactions.find_one({"id": tx["id"]}, {"_id": 0}) or tx


@router.post("/transactions", response_model=Transaction)
async def create_transaction(
    tx: TransactionCreate,
    current_user: dict = Depends(get_current_user)
):
    """Create a new transaction (buy tokens)"""
    provider = await db.providers.find_one({"code": tx.provider_code}, {"_id": 0})
    if not provider:
        raise HTTPException(status_code=400, detail="Invalid provider")
    
    expires_at = None
    if provider.get("type") == "tv":
        expires_at = (datetime.now(timezone.utc) + timedelta(days=30)).isoformat()
    
    payment_expires_at = (datetime.now(timezone.utc) + timedelta(minutes=PAYMENT_TIMEOUT_MINUTES)).isoformat()
    
    validated_name = (tx.customer_name or "").strip() or None

    transaction = Transaction(
        user_id=current_user["id"],
        provider_code=tx.provider_code,
        account_number=tx.account_number,
        amount=tx.amount,
        package_name=tx.package_name,
        customer_name=validated_name,
        expires_at=expires_at,
    )
    
    tx_dict = transaction.model_dump()
    checkout = await compute_checkout_with_credit(current_user["id"], tx.amount)
    fee = checkout["fee"]
    tx_dict["fee"] = fee
    tx_dict["total"] = checkout["total"]
    tx_dict["credit_repayment"] = checkout["credit_repayment"]
    tx_dict["credit_id"] = checkout["credit_id"]
    tx_dict["charge_base"] = checkout["charge_base"]
    tx_dict["payment_expires_at"] = payment_expires_at
    stored = prepare_transaction_for_storage(tx_dict)
    
    await db.transactions.insert_one(stored)
    response = decrypt_transaction_for_api(stored)
    
    return {
        **response,
        "payment_timeout_seconds": PAYMENT_TIMEOUT_MINUTES * 60,
        "credit_repayment": checkout["credit_repayment"],
        "has_outstanding_credit": checkout["has_outstanding_credit"],
        "credit_due_date": checkout.get("credit_due_date"),
        "credit_is_overdue": checkout.get("credit_is_overdue"),
        "charge_base": checkout["charge_base"],
    }


@router.get("/transactions", response_model=List[Transaction])
async def get_transactions(
    limit: int = 50,
    current_user: dict = Depends(get_current_user)
):
    """Get transaction history"""
    transactions = await db.transactions.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("created_at", -1).to_list(limit)
    return decrypt_transactions_list(transactions)


@router.get("/transactions/{tx_id}", response_model=Transaction)
async def get_transaction(
    tx_id: str,
    current_user: dict = Depends(get_current_user)
):
    """Get a specific transaction"""
    tx = await db.transactions.find_one(
        {"id": tx_id, "user_id": current_user["id"]},
        {"_id": 0}
    )
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")
    return Transaction(**sanitize_transaction_for_api(tx))


def _schedule_fulfillment_if_needed(
    background_tasks: BackgroundTasks,
    tx: dict,
) -> None:
    if not tx:
        return
    if tx.get("bill_fulfilled") and tx.get("token"):
        return
    if tx.get("status") in ("processing", "fulfillment_failed", "paid_settling"):
        background_tasks.add_task(_background_fulfill_transaction, tx["id"])


@router.get("/transactions/status/ref/{reference}")
async def get_transaction_status_by_reference(
    reference: str,
    background_tasks: BackgroundTasks,
    sync: bool = True,
    quick: bool = True,
):
    """Public status lookup by PayChangu tx_ref / transaction reference (payment callback)."""
    tx = await db.transactions.find_one({"reference": reference}, {"_id": 0})
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")

    if sync and tx.get("status") in ("pending", "processing", "fulfillment_failed"):
        tx = await _sync_pending_from_paychangu(
            tx,
            quick=quick,
            defer_fulfillment=quick,
        )
        _schedule_fulfillment_if_needed(background_tasks, tx)

    plain = sanitize_transaction_for_api(tx)
    return {
        "id": plain["id"],
        "status": plain["status"],
        "token": plain.get("token"),
        "token_units": plain.get("token_units"),
        "bill_fulfilled": plain.get("bill_fulfilled", False),
        "provider_code": plain["provider_code"],
        "account_number": plain["account_number"],
        "amount": plain["amount"],
        "fee": plain.get("fee"),
        "total": plain.get("total"),
        "reference": plain["reference"],
        "customer_name": plain.get("customer_name"),
        "settlement_status": plain.get("settlement_status"),
        "payment_settling": plain.get("payment_settling"),
        "completed_at": plain.get("completed_at"),
        "fulfillment_error": plain.get("fulfillment_error"),
        "synced_with_paychangu": tx.get("status") not in ("pending",),
        "is_org_bulk": tx.get("is_org_bulk", False),
        "is_landlord_bulk": tx.get("is_landlord_bulk", False),
        "bulk_tokens": tx.get("bulk_tokens"),
    }


@router.get("/transactions/status/{tx_id}")
async def get_transaction_status_public(
    tx_id: str,
    background_tasks: BackgroundTasks,
    sync: bool = True,
    quick: bool = True,
):
    """Get transaction status (public - for payment callbacks). Syncs with PayChangu when still pending."""
    tx = await db.transactions.find_one({"id": tx_id}, {"_id": 0})
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")

    if sync and tx.get("status") in ("pending", "processing", "fulfillment_failed"):
        tx = await _sync_pending_from_paychangu(
            tx,
            quick=quick,
            defer_fulfillment=quick,
        )
        _schedule_fulfillment_if_needed(background_tasks, tx)
    
    plain = sanitize_transaction_for_api(tx)
    return {
        "id": plain["id"],
        "status": plain["status"],
        "token": plain.get("token"),
        "token_units": plain.get("token_units"),
        "bill_fulfilled": plain.get("bill_fulfilled", False),
        "provider_code": plain["provider_code"],
        "account_number": plain["account_number"],
        "amount": plain["amount"],
        "fee": plain.get("fee"),
        "total": plain.get("total"),
        "reference": plain["reference"],
        "customer_name": plain.get("customer_name"),
        "settlement_status": plain.get("settlement_status"),
        "payment_settling": plain.get("payment_settling"),
        "completed_at": plain.get("completed_at"),
        "fulfillment_error": plain.get("fulfillment_error"),
        "synced_with_paychangu": tx.get("status") not in ("pending",),
        "is_org_bulk": tx.get("is_org_bulk", False),
        "is_landlord_bulk": tx.get("is_landlord_bulk", False),
        "bulk_tokens": tx.get("bulk_tokens"),
    }


@router.post("/payments/fulfill/{transaction_id}")
async def retry_bill_fulfillment(
    transaction_id: str,
    current_user: dict = Depends(get_current_user),
):
    """
    Retry PayChangu bill pay for a paid transaction that did not receive a token.
    Use when status is fulfillment_failed or processing after customer paid.
    """
    tx = await db.transactions.find_one(
        {"id": transaction_id, "user_id": current_user["id"]},
        {"_id": 0},
    )
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")

    if tx.get("bill_fulfilled") and tx.get("token"):
        plain = sanitize_transaction_for_api(tx)
        return {"success": True, "message": "Token already issued", "transaction": plain}

    if tx.get("status") not in ("processing", "fulfillment_failed", "success"):
        raise HTTPException(
            status_code=400,
            detail="Transaction payment must be confirmed before fulfillment",
        )

    fulfillment = await _run_bill_fulfillment(tx)
    reference = tx.get("reference")
    if fulfillment.get("success") and fulfillment.get("token"):
        token = fulfillment["token"]
        await db.transactions.update_one(
            {"reference": reference},
            {
                "$set": {
                    "status": "success",
                    "token": token,
                    "token_units": fulfillment.get("token_units"),
                    "bill_fulfilled": True,
                    "fulfillment_error": None,
                    "completed_at": datetime.now(timezone.utc).isoformat(),
                }
            },
        )
        updated = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
        if updated:
            await on_utility_payment_success(
                updated,
                token_units=fulfillment.get("token_units"),
            )
        return {
            "success": True,
            "message": "Utility token issued",
            "transaction": sanitize_transaction_for_api(updated),
        }

    err = fulfillment.get("message", "Fulfillment failed")
    await db.transactions.update_one(
        {"reference": reference},
        {"$set": {"status": "fulfillment_failed", "fulfillment_error": err}},
    )
    raise HTTPException(status_code=502, detail=err)


@router.post("/payments/verify/{transaction_id}")
async def verify_payment_status(
    transaction_id: str,
    current_user: dict = Depends(get_current_user),
):
    """
    Re-check PayChangu for a pending payment and update local status.
    Use when the app shows pending but the customer completed checkout.
    """
    tx = await db.transactions.find_one(
        {"id": transaction_id, "user_id": current_user["id"]},
        {"_id": 0},
    )
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")

    if tx.get("status") not in ("pending", "processing"):
        plain = sanitize_transaction_for_api(tx)
        return {
            "success": True,
            "message": "Transaction already finalized",
            "transaction": plain,
            "paychangu_verified": False,
        }

    updated = await _sync_pending_from_paychangu(tx)
    plain = sanitize_transaction_for_api(updated)
    verification = await verify_payment_by_tx_ref(updated.get("reference", ""))

    return {
        "success": True,
        "message": (
            "Payment confirmed with PayChangu"
            if plain["status"] == "success"
            else "Still pending on PayChangu — customer may not have paid yet"
        ),
        "transaction": plain,
        "paychangu_verified": verification.get("success", False),
        "paychangu_status": verification.get("paychangu_status"),
    }


# ============== PAYMENT ENDPOINTS ==============

@router.get("/payments/status/{transaction_id}")
async def get_payment_status(
    transaction_id: str,
    sync: bool = True,
    current_user: dict = Depends(get_current_user),
):
    """Get payment status, optional PayChangu sync, token when issued."""
    tx = await db.transactions.find_one(
        {"id": transaction_id, "user_id": current_user["id"]},
        {"_id": 0},
    )

    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")

    if sync and tx.get("status") in ("pending", "processing", "fulfillment_failed"):
        tx = await _sync_pending_from_paychangu(tx)

    payment_expires_at = tx.get("payment_expires_at")
    remaining_seconds = 0
    is_expired = False

    if payment_expires_at and tx["status"] == "pending":
        expires = datetime.fromisoformat(payment_expires_at)
        now = datetime.now(timezone.utc)

        if now > expires:
            is_expired = True
            await db.transactions.update_one(
                {"id": transaction_id},
                {"$set": {"status": "expired"}},
            )
            tx = await db.transactions.find_one({"id": transaction_id}, {"_id": 0}) or tx
        else:
            remaining_seconds = int((expires - now).total_seconds())

    plain = sanitize_transaction_for_api(tx)
    status = "expired" if is_expired else plain["status"]

    return {
        "transaction_id": transaction_id,
        "status": status,
        "token": plain.get("token"),
        "token_units": plain.get("token_units"),
        "bill_fulfilled": plain.get("bill_fulfilled", False),
        "reference": plain.get("reference"),
        "customer_name": plain.get("customer_name"),
        "fulfillment_error": plain.get("fulfillment_error"),
        "payment_settling": plain.get("payment_settling"),
        "remaining_seconds": remaining_seconds,
        "is_expired": is_expired,
        "payment_expires_at": payment_expires_at,
        "is_org_bulk": tx.get("is_org_bulk", False),
        "is_landlord_bulk": tx.get("is_landlord_bulk", False),
        "bulk_tokens": tx.get("bulk_tokens"),
    }


@router.post("/payments/initiate")
async def initiate_payment(
    transaction_id: str,
    client: Optional[str] = Query(
        None,
        description="Set to app for Flutter/mobile (HTTPS app-return → myutilities:// deep link)",
    ),
    current_user: dict = Depends(get_current_user),
):
    """Initiate payment via PayChangu"""
    tx = await db.transactions.find_one(
        {"id": transaction_id, "user_id": current_user["id"]},
        {"_id": 0}
    )
    
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")
    
    if tx["status"] != "pending":
        raise HTTPException(status_code=400, detail="Transaction already processed")
    
    payment_expires_at = tx.get("payment_expires_at")
    if payment_expires_at:
        expires = datetime.fromisoformat(payment_expires_at)
        if datetime.now(timezone.utc) > expires:
            await db.transactions.update_one(
                {"id": transaction_id},
                {"$set": {"status": "expired"}}
            )
            raise HTTPException(status_code=400, detail="Payment session expired. Please create a new transaction.")
    
    provider = await db.providers.find_one({"code": tx["provider_code"]}, {"_id": 0})
    provider_name = provider["name"] if provider else tx["provider_code"]
    
    description = f"{provider_name} - {tx['account_number']}"
    if tx.get("package_name"):
        description = f"{tx['package_name']} - {tx['account_number']}"
    
    if not PAYCHANGU_SECRET_KEY:
        if IS_PRODUCTION:
            raise HTTPException(
                status_code=503,
                detail="Payment provider is not configured. Contact support.",
            )
        raise HTTPException(
            status_code=503,
            detail="PayChangu is not configured. Set PAYCHANGU_SECRET_KEY or DEMO_MODE=true for local testing.",
        )

    if DEMO_MODE:
        raise HTTPException(
            status_code=503,
            detail="Demo mode cannot issue real utility tokens. Set DEMO_MODE=false and use live PayChangu keys.",
        )
    
    try:
        frontend_url = FRONTEND_URL

        if not frontend_url:
            raise HTTPException(status_code=500, detail="FRONTEND_URL environment variable not configured")

        pay_return, pay_cancel = _paychangu_browser_urls(tx["reference"], client=client)
        logger.info("PayChangu browser URLs — return: %s cancel: %s", pay_return, pay_cancel)

        charge_total = int(tx.get("total") or calculate_total_with_fee(tx["amount"]))
        credit_repayment = int(tx.get("credit_repayment") or 0)
        utility_amount = int(tx["amount"])
        payload = {
            "amount": str(charge_total),
            "currency": "MWK",
            "email": current_user.get("email") or BUSINESS_EMAIL,
            "first_name": current_user.get("full_name", "Customer").split()[0] if current_user.get("full_name") else "Customer",
            "last_name": current_user.get("full_name", "User").split()[-1] if current_user.get("full_name") else "User",
            "callback_url": pay_return,
            "return_url": pay_cancel,
            "tx_ref": tx["reference"],
            "customization": {
                "title": SITE_DISPLAY_NAME,
                "description": description,
            },
            "meta": {
                "transaction_id": transaction_id,
                "provider": tx["provider_code"],
                "account_number": tx["account_number"],
                "user_id": current_user["id"],
                "utility_amount_mwk": utility_amount,
                "credit_repayment_mwk": credit_repayment,
                "credit_id": tx.get("credit_id"),
                "platform_fee_mwk": int(tx.get("fee") or calculate_platform_fee(tx.get("charge_base") or tx["amount"])),
                "total_charged_mwk": charge_total,
            }
        }
        
        logger.info(f"Initiating PayChangu payment: {tx['reference']}")
        
        async with httpx.AsyncClient() as http_client:
            response = await http_client.post(
                f"{PAYCHANGU_BASE_URL}/payment",
                json=payload,
                headers={
                    "Authorization": f"Bearer {PAYCHANGU_SECRET_KEY}",
                    "Content-Type": "application/json",
                    "Accept": "application/json"
                },
                timeout=30.0
            )
            
            logger.info(f"PayChangu response: {response.status_code}")
            
            if response.status_code in [200, 201]:
                data = response.json()
                payment_url = data.get("data", {}).get("checkout_url") or data.get("data", {}).get("link") or data.get("link")
                
                if payment_url:
                    await db.transactions.update_one(
                        {"id": transaction_id},
                        {"$set": {"payment_url": payment_url}}
                    )
                    
                    return {
                        "success": True,
                        "payment_url": payment_url,
                        "reference": tx["reference"],
                        "message": "Redirecting to payment..."
                    }
                else:
                    raise HTTPException(status_code=500, detail="No payment URL received")
            else:
                logger.error(f"PayChangu error: {response.text}")
                raise HTTPException(status_code=response.status_code, detail="Payment initiation failed")
                
    except httpx.TimeoutException:
        raise HTTPException(status_code=504, detail="Payment service timeout")
    except httpx.RequestError as e:
        logger.error(f"PayChangu request error: {e}")
        raise HTTPException(status_code=500, detail="Payment service unavailable")


@router.post("/webhook/paychangu")
async def handle_paychangu_webhook(request: Request):
    """Handle PayChangu IPN/webhook (configure URL in PayChangu dashboard)."""
    body = await request.body()
    signature = request.headers.get("Signature") or request.headers.get("signature")

    if not verify_signature(body, signature, PAYCHANGU_WEBHOOK_SECRET):
        logger.error("PayChangu webhook signature verification failed")
        raise HTTPException(status_code=401, detail="Invalid webhook signature")

    try:
        payload = json.loads(body.decode("utf-8") or "{}")
    except json.JSONDecodeError:
        raise HTTPException(status_code=400, detail="Invalid JSON payload")

    logger.info("PayChangu webhook event: %s", payload.get("event_type", "unknown"))

    reference, status = parse_payment_status(payload)

    if not reference:
        return {"received": True}
    
    await db.webhook_logs.insert_one({
        "id": str(uuid.uuid4()),
        "reference": reference,
        "payload": payload,
        "created_at": datetime.now(timezone.utc).isoformat()
    })
    
    tx = await db.transactions.find_one({"reference": reference}, {"_id": 0})
    new_status = "pending"
    if tx:
        new_status = await _apply_payment_status_update(tx, status)
    
    return {"received": True, "status": new_status}


def _paychangu_browser_urls(reference: str, client: Optional[str] = None) -> tuple[str, str]:
    """
    URLs PayChangu sends the customer's browser to after checkout.

    In dev, PayChangu often strips :8001/:3000 from localhost URLs and uses port 80.
    Run scripts/dev-localhost80-redirect.py (sudo) so http://localhost/... forwards correctly.

    client=app: HTTPS /api/payment/app-return → myutilities:// deep link (Flutter).
    """
    use_app = (client or "").strip().lower() in ("app", "mobile", "flutter")
    if use_app:
        backend_url = _paychangu_return_base_url()
        pay_return = f"{backend_url}/api/payment/app-return?tx_ref={reference}"
        pay_cancel = f"{backend_url}/api/payment/app-return?tx_ref={reference}&status=cancelled"
        return pay_return, pay_cancel

    if not IS_PRODUCTION:
        # PayChangu strips :3000/:8001 → http://localhost (port 80). Use backend return so
        # dev-localhost80-redirect.py can forward /api/* → :8001, or open :8001 directly.
        backend_url = _paychangu_return_base_url()
        pay_return = f"{backend_url}/api/payment/return?tx_ref={reference}"
        pay_cancel = f"{backend_url}/api/payment/return?tx_ref={reference}&status=cancelled"
    else:
        backend_url = _paychangu_return_base_url()
        pay_return = f"{backend_url}/api/payment/return?tx_ref={reference}"
        pay_cancel = f"{backend_url}/api/payment/return?tx_ref={reference}&status=cancelled"
    return pay_return, pay_cancel


def _paychangu_return_base_url() -> str:
    """URL PayChangu sends the browser to — must be reachable (dev: always :8001, not bare :80)."""
    base = (BACKEND_URL or FRONTEND_URL or "http://localhost:8001").rstrip("/")
    if IS_PRODUCTION:
        return base
    from urllib.parse import urlparse

    parsed = urlparse(base)
    host = (parsed.hostname or "").lower()
    port = parsed.port
    if host in ("localhost", "127.0.0.1") and port in (None, 80, 443):
        return f"http://{host}:8001"
    return base


def _resolve_frontend_callback_base(request: Optional[Request] = None) -> str:
    """SPA URL for /payment/callback — dev npm start lives on :3000, not bare localhost:80."""
    frontend_url = FRONTEND_URL or "http://localhost:3000"
    if IS_PRODUCTION:
        return frontend_url.rstrip("/")

    from urllib.parse import urlparse

    parsed = urlparse(frontend_url)
    host = (parsed.hostname or "").lower()
    port = parsed.port
    if host in ("localhost", "127.0.0.1") and port in (None, 80, 443):
        return f"http://{host}:3000"

    if request:
        req_host = (request.headers.get("host") or "").split(":")[0].lower()
        req_port = request.headers.get("host", "").split(":")[-1]
        if req_host in ("localhost", "127.0.0.1") and req_port in (req_host, "80", "443"):
            return f"http://{req_host}:3000"

    return frontend_url.rstrip("/")


def _payment_callback_url(
    *,
    tx_ref: Optional[str] = None,
    tx_id: Optional[str] = None,
    status: Optional[str] = None,
    request: Optional[Request] = None,
) -> str:
    frontend_url = _resolve_frontend_callback_base(request)
    params = []
    if tx_ref:
        params.append(f"tx_ref={tx_ref}")
    if tx_id:
        params.append(f"tx={tx_id}")
    if status:
        params.append(f"status={status}")
    qs = "&".join(params)
    return f"{frontend_url}/payment/callback{f'?{qs}' if qs else ''}"


def _html_payment_redirect(url: str) -> HTMLResponse:
    """HTML redirect — avoids blank page when PayChangu webviews ignore empty 302 bodies."""
    import html as html_module

    safe_href = html_module.escape(url, quote=True)
    js_url = json.dumps(url)
    body = f"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8"/>
  <meta http-equiv="refresh" content="0;url={safe_href}"/>
  <title>Payment complete · {html_module.escape(SITE_DISPLAY_NAME)}</title>
  <script>window.location.replace({js_url});</script>
</head>
<body style="font-family:system-ui,sans-serif;text-align:center;padding:3rem;background:#f4f4f5;color:#18181b">
  <p>Payment received. Taking you to your receipt…</p>
  <p><a href="{safe_href}">Continue</a> if you are not redirected automatically.</p>
</body>
</html>"""
    return HTMLResponse(content=body, status_code=200)


@router.get("/payment/return")
async def payment_return_get(
    request: Request,
    background_tasks: BackgroundTasks,
    tx_ref: Optional[str] = None,
    status: Optional[str] = None,
    transaction_id: Optional[str] = None
):
    """Legacy PayChangu redirect target — forwards to the React payment callback page."""
    logger.info(
        "Payment return GET - tx_ref: %s, status: %s, transaction_id: %s, query: %s",
        tx_ref,
        status,
        transaction_id,
        dict(request.query_params),
    )

    tx = None
    if tx_ref:
        tx = await db.transactions.find_one({"reference": tx_ref}, {"_id": 0})
    elif transaction_id:
        tx = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})

    if tx:
        if status:
            status_lower = status.lower()
            if status_lower in ["successful", "success", "completed", "paid", "approved"]:
                await _apply_payment_status_update(tx, status_lower, defer_fulfillment=True)
                tx = await db.transactions.find_one({"id": tx["id"]}, {"_id": 0}) or tx
                _schedule_fulfillment_if_needed(background_tasks, tx)
            elif status_lower in ["failed", "declined", "cancelled", "canceled", "expired"]:
                await _apply_payment_status_update(tx, status_lower)
                tx = await db.transactions.find_one({"id": tx["id"]}, {"_id": 0}) or tx
        elif tx.get("status") in ("pending", "processing", "fulfillment_failed"):
            tx = await _sync_pending_from_paychangu(
                tx,
                quick=True,
                defer_fulfillment=True,
            )
            _schedule_fulfillment_if_needed(background_tasks, tx)

    redirect_url = _payment_callback_url(
        tx_ref=tx_ref or (tx.get("reference") if tx else None),
        tx_id=tx["id"] if tx else transaction_id,
        status=status or (tx.get("status") if tx else None),
        request=request,
    )
    logger.info("Redirecting payment return to: %s", redirect_url)

    return _html_payment_redirect(redirect_url)


def _app_deep_link_url(
    *,
    tx_ref: Optional[str] = None,
    tx_id: Optional[str] = None,
    status: Optional[str] = None,
) -> str:
    """Custom scheme opened by Flutter after PayChangu checkout (mobile)."""
    params = []
    if tx_ref:
        params.append(f"tx_ref={tx_ref}")
    if tx_id:
        params.append(f"tx={tx_id}")
    if status:
        params.append(f"status={status}")
    qs = "&".join(params)
    return f"myutilities://payment/callback{f'?{qs}' if qs else ''}"


@router.get("/payment/app-return")
async def payment_app_return_get(
    request: Request,
    background_tasks: BackgroundTasks,
    tx_ref: Optional[str] = None,
    status: Optional[str] = None,
    transaction_id: Optional[str] = None,
):
    """
    Mobile PayChangu return URL (HTTPS). Syncs payment then redirects to myutilities://
    so the Flutter app can show the utility token.
    """
    logger.info(
        "Payment app-return GET - tx_ref: %s, status: %s, transaction_id: %s",
        tx_ref,
        status,
        transaction_id,
    )

    tx = None
    if tx_ref:
        tx = await db.transactions.find_one({"reference": tx_ref}, {"_id": 0})
    elif transaction_id:
        tx = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})

    if tx:
        if status:
            status_lower = status.lower()
            if status_lower in ["successful", "success", "completed", "paid", "approved"]:
                await _apply_payment_status_update(tx, status_lower, defer_fulfillment=True)
                tx = await db.transactions.find_one({"id": tx["id"]}, {"_id": 0}) or tx
                _schedule_fulfillment_if_needed(background_tasks, tx)
            elif status_lower in ["failed", "declined", "cancelled", "canceled", "expired"]:
                await _apply_payment_status_update(tx, status_lower)
                tx = await db.transactions.find_one({"id": tx["id"]}, {"_id": 0}) or tx
        elif tx.get("status") in ("pending", "processing", "fulfillment_failed"):
            tx = await _sync_pending_from_paychangu(
                tx,
                quick=True,
                defer_fulfillment=True,
            )
            _schedule_fulfillment_if_needed(background_tasks, tx)

    deep_link = _app_deep_link_url(
        tx_ref=tx_ref or (tx.get("reference") if tx else None),
        tx_id=tx["id"] if tx else transaction_id,
        status=status or (tx.get("status") if tx else None),
    )
    logger.info("Redirecting payment app-return to deep link: %s", deep_link)
    return _html_payment_redirect(deep_link)
