"""
Transaction Routes
"""
import json
import os
import time
import uuid
import logging
import httpx
from datetime import datetime, timezone, timedelta
from typing import List, Optional
from fastapi import APIRouter, HTTPException, Depends, Request, Query
from fastapi.responses import HTMLResponse

from pydantic import BaseModel

from models.schemas import Transaction, TransactionCreate
from utils.database import db
from utils.auth import get_current_user
from utils.fees import calculate_platform_fee, calculate_total_with_fee
from utils.amount_limits import validate_payment_amount
from utils.field_encryption import decrypt_value
from services.paychangu_service import (
    verify_payment_by_tx_ref,
    fulfill_utility_purchase,
    get_mobile_money_operators,
    initiate_direct_charge,
    verify_direct_charge,
    initiate_bank_transfer_charge,
    verify_bank_transfer_charge,
    normalize_account_type,
    ensure_collection_in_main_balance,
)
from services.meter_engine import credit_meter_from_transaction
from services.push_service import create_and_deliver_notification
from services.refund_service import refund_failed_fulfillment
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
)
from utils.field_encryption import encrypt_value, decrypt_value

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
    return await create_and_deliver_notification(
        user_id=user_id,
        title=title,
        message=message,
        notification_type=notification_type,
        data=data,
    )


async def _run_bill_fulfillment(tx: dict) -> dict:
    """Pay utility via PayChangu bills/pay and return real provider token."""
    if tx.get("bill_fulfilled"):
        # Already fulfilled — tax/duty payments (e.g. MRA) are confirmed without
        # ever receiving a token, so don't require one to short-circuit here.
        return {"success": True, "token": tx.get("token"), "token_units": tx.get("token_units")}

    user = await db.users.find_one({"id": tx["user_id"]}, {"_id": 0})
    customer_name = (tx.get("customer_name") or "").strip() or (user or {}).get("full_name")
    account = decrypt_value(tx.get("account_number", ""))

    return await fulfill_utility_purchase(
        provider_code=tx["provider_code"],
        account_number=account,
        amount=float(tx["amount"]),
        reference=tx["reference"],
        customer_name=customer_name,
        account_type=tx.get("account_type"),
    )


async def _apply_payment_status_update(tx: dict, paychangu_status: str) -> str:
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

        await ensure_collection_in_main_balance(float(tx.get("amount") or 0))

        fulfillment = await _run_bill_fulfillment(tx)
        provider = await db.providers.find_one({"code": tx["provider_code"]}, {"_id": 0})

        if fulfillment.get("success"):
            token = fulfillment.get("token")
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
            await credit_meter_from_transaction(tx, token_units)
            if token:
                notif_title, notif_message = "Token Ready", f"Your {tx['provider_code']} token is ready. Token: {token[:12]}..."
            else:
                notif_title, notif_message = "Payment Confirmed", f"Your {tx['provider_code']} payment (MWK {tx['amount']:,.0f}) has been confirmed."
            await create_notification(
                user_id=tx["user_id"],
                title=notif_title,
                message=notif_message,
                notification_type="payment_success",
                data={
                    "transaction_id": tx["id"],
                    "provider_code": tx["provider_code"],
                    "amount": tx["amount"],
                    "token": token,
                },
            )
            from services.whatsapp_bot import notify_whatsapp_payment
            await notify_whatsapp_payment(tx, kind="success", token=token)
            logger.info("Transaction %s fulfilled (token=%s)", reference, bool(token))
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
        from services.whatsapp_bot import notify_whatsapp_payment
        await notify_whatsapp_payment(
            tx,
            kind="pending" if settling else "failed",
            extra=(
                "Payment received. We are still issuing your token — we will message you here."
                if settling
                else "Payment received but the token could not be issued yet. We will keep trying, or WhatsApp support with your receipt."
            ),
        )
        logger.error("Transaction %s fulfillment: %s", reference, err_msg)

        return new_status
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
        from services.whatsapp_bot import notify_whatsapp_payment
        await notify_whatsapp_payment(tx, kind="failed")

    await db.transactions.update_one({"reference": reference}, {"$set": update_data})
    logger.info(
        "Transaction %s synced from PayChangu: %s -> %s",
        reference,
        tx.get("status"),
        new_status,
    )
    return new_status


async def _verify_paychangu_payment(tx: dict) -> dict:
    """Route verification to the correct PayChangu endpoint by payment method."""
    reference = tx.get("reference")
    method = tx.get("payment_method")
    if method == "mobile_money_direct":
        return await verify_direct_charge(reference)
    if method == "bank_transfer_direct":
        return await verify_bank_transfer_charge(reference)
    return await verify_payment_by_tx_ref(reference)


async def _sync_pending_from_paychangu(tx: dict) -> dict:
    """Sync payment status and retry bill fulfillment when needed."""
    status = tx.get("status")

    if status in ("fulfillment_failed", "processing", "paid_settling") and tx.get("reference"):
        fulfillment = await _run_bill_fulfillment(tx)
        reference = tx["reference"]
        if fulfillment.get("success"):
            await db.transactions.update_one(
                {"reference": reference},
                {
                    "$set": {
                        "status": "success",
                        "token": fulfillment.get("token"),
                        "token_units": fulfillment.get("token_units"),
                        "bill_fulfilled": True,
                        "fulfillment_error": None,
                        "completed_at": datetime.now(timezone.utc).isoformat(),
                    }
                },
            )
            await credit_meter_from_transaction(tx, fulfillment.get("token_units"))
        return await db.transactions.find_one({"id": tx["id"]}, {"_id": 0}) or tx

    if status not in ("pending", "processing"):
        return tx
    if DEMO_MODE or not PAYCHANGU_SECRET_KEY:
        return tx

    reference = tx.get("reference")
    if not reference:
        return tx

    # Direct charges verify via charge endpoints; hosted checkout uses verify-payment
    verification = await _verify_paychangu_payment(tx)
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
    await _apply_payment_status_update(tx, paychangu_status)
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

    await validate_payment_amount(current_user["id"], tx.amount, provider_code=tx.provider_code)
    
    expires_at = None
    if provider.get("type") == "tv":
        expires_at = (datetime.now(timezone.utc) + timedelta(days=30)).isoformat()
    
    payment_expires_at = (datetime.now(timezone.utc) + timedelta(minutes=PAYMENT_TIMEOUT_MINUTES)).isoformat()
    
    validated_name = (tx.customer_name or "").strip() or None
    account_type = normalize_account_type(tx.provider_code, tx.account_type)
    # Never persist ciphertext pasted from a buggy client — normalize to plaintext first.
    plain_account = decrypt_value(tx.account_number) or (tx.account_number or "").strip()
    if not plain_account or plain_account.startswith("enc:v1:"):
        raise HTTPException(status_code=400, detail="Invalid meter/account number")

    transaction = Transaction(
        user_id=current_user["id"],
        provider_code=tx.provider_code,
        account_number=plain_account,
        account_type=account_type,
        amount=tx.amount,
        package_name=tx.package_name,
        customer_name=validated_name,
        expires_at=expires_at,
    )
    
    tx_dict = transaction.model_dump()
    fee = calculate_platform_fee(tx.amount)
    tx_dict["fee"] = fee
    tx_dict["total"] = calculate_total_with_fee(tx.amount)
    tx_dict["payment_expires_at"] = payment_expires_at
    stored = prepare_transaction_for_storage(tx_dict)
    
    await db.transactions.insert_one(stored)
    response = decrypt_transaction_for_api(stored)
    
    return {
        **response,
        "payment_timeout_seconds": PAYMENT_TIMEOUT_MINUTES * 60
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
    return Transaction(**decrypt_transaction_for_api(tx))


@router.get("/transactions/status/ref/{reference}")
async def get_transaction_status_by_reference(reference: str, sync: bool = True):
    """Public status lookup by PayChangu tx_ref / transaction reference (payment callback)."""
    tx = await db.transactions.find_one({"reference": reference}, {"_id": 0})
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")

    if sync and tx.get("status") in ("pending", "processing", "fulfillment_failed"):
        tx = await _sync_pending_from_paychangu(tx)

    plain = decrypt_transaction_for_api(tx)
    return {
        "id": plain["id"],
        "status": plain["status"],
        "token": plain.get("token"),
        "token_units": plain.get("token_units"),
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
    }


@router.get("/transactions/status/{tx_id}")
async def get_transaction_status_public(tx_id: str, sync: bool = True):
    """Get transaction status (public - for payment callbacks). Syncs with PayChangu when still pending."""
    tx = await db.transactions.find_one({"id": tx_id}, {"_id": 0})
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")

    if sync and tx.get("status") in ("pending", "processing", "fulfillment_failed"):
        tx = await _sync_pending_from_paychangu(tx)
    
    plain = decrypt_transaction_for_api(tx)
    return {
        "id": plain["id"],
        "status": plain["status"],
        "token": plain.get("token"),
        "token_units": plain.get("token_units"),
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

    if tx.get("bill_fulfilled"):
        plain = decrypt_transaction_for_api(tx)
        message = "Token already issued" if tx.get("token") else "Payment already fulfilled"
        return {"success": True, "message": message, "transaction": plain}

    if tx.get("status") not in ("processing", "fulfillment_failed", "success"):
        raise HTTPException(
            status_code=400,
            detail="Transaction payment must be confirmed before fulfillment",
        )

    fulfillment = await _run_bill_fulfillment(tx)
    reference = tx.get("reference")
    if fulfillment.get("success"):
        token = fulfillment.get("token")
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
        await credit_meter_from_transaction(tx, fulfillment.get("token_units"))
        updated = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
        return {
            "success": True,
            "message": "Utility token issued" if token else "Payment confirmed",
            "transaction": decrypt_transaction_for_api(updated),
        }

    err = fulfillment.get("message", "Fulfillment failed")
    settling = fulfillment.get("settling", False)
    new_status = "processing" if settling else "fulfillment_failed"
    await db.transactions.update_one(
        {"reference": reference},
        {
            "$set": {
                "status": new_status,
                "fulfillment_error": err,
                "payment_settling": settling,
            }
        },
    )
    if not settling:
        updated = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
        plain = decrypt_transaction_for_api(updated) if updated else None
        return {
            "success": False,
            "message": err,
            "transaction": plain,
        }
    raise HTTPException(status_code=502, detail=err)


@router.post("/payments/refund/{transaction_id}")
async def request_fulfillment_refund(
    transaction_id: str,
    current_user: dict = Depends(get_current_user),
):
    """
    Refund a paid transaction to the customer's original payment method when utility
    delivery failed. Wallet payments are credited back to the in-app wallet.
    """
    tx = await db.transactions.find_one(
        {"id": transaction_id, "user_id": current_user["id"]},
        {"_id": 0},
    )
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")

    result = await refund_failed_fulfillment(
        tx,
        source="user_request",
        user=current_user,
    )
    if not result.get("success"):
        raise HTTPException(status_code=400, detail=result.get("message", "Refund failed"))

    updated = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
    return {
        **result,
        "transaction": decrypt_transaction_for_api(updated),
    }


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
        plain = decrypt_transaction_for_api(tx)
        return {
            "success": True,
            "message": "Transaction already finalized",
            "transaction": plain,
            "paychangu_verified": False,
        }

    updated = await _sync_pending_from_paychangu(tx)
    plain = decrypt_transaction_for_api(updated)
    verification = await _verify_paychangu_payment(updated)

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

    plain = decrypt_transaction_for_api(tx)
    status = "expired" if is_expired else plain["status"]

    bank_account = None
    if tx.get("payment_method") == "bank_transfer_direct" and status == "pending":
        bank_account = {
            "bank_name": tx.get("bank_name"),
            "account_number": decrypt_value(tx.get("bank_account_number", "")),
            "account_name": tx.get("bank_account_name"),
            "amount": tx.get("bank_transfer_amount"),
            "expires_at": tx.get("bank_account_expires_at"),
        }

    return {
        "transaction_id": transaction_id,
        "status": status,
        "token": plain.get("token"),
        "token_units": plain.get("token_units"),
        "reference": plain.get("reference"),
        "customer_name": plain.get("customer_name"),
        "fulfillment_error": plain.get("fulfillment_error"),
        "remaining_seconds": remaining_seconds,
        "is_expired": is_expired,
        "payment_expires_at": payment_expires_at,
        "payment_method": tx.get("payment_method"),
        "bank_account": bank_account,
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
    plain_account = decrypt_value(tx.get("account_number", "")) or ""

    description = f"{provider_name} - {plain_account}"
    if tx.get("package_name"):
        description = f"{tx['package_name']} - {plain_account}"
    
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
                "account_number": plain_account,
                "user_id": current_user["id"],
                "utility_amount_mwk": int(tx["amount"]),
                "platform_fee_mwk": int(tx.get("fee") or calculate_platform_fee(tx["amount"])),
                "total_charged_mwk": charge_total,
            }
        }
        
        logger.info(f"Initiating PayChangu payment: {tx['reference']}")
        
        call_started = time.perf_counter()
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
            call_ms = (time.perf_counter() - call_started) * 1000
            # Call-time telemetry: if checkout creation stays consistently fast
            # (~1-2s live), PayChangu Direct Charge (mobile-money/payments/initialize)
            # is a viable no-redirect upgrade path.
            logger.info(
                "PayChangu /payment call time %.0fms (status %s) for %s",
                call_ms,
                response.status_code,
                tx["reference"],
            )
            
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


# ============== MOBILE MONEY DIRECT CHARGE (instant, no redirect) ==============

class DirectChargeRequest(BaseModel):
    transaction_id: str
    mobile: str
    operator_ref_id: Optional[str] = None
    operator: Optional[str] = None  # short_code fallback: "airtel" / "tnm"


def _normalize_momo_number(mobile: str) -> str:
    """PayChangu expects local format (e.g. 0991234567)."""
    digits = "".join(c for c in (mobile or "") if c.isdigit())
    if digits.startswith("265") and len(digits) == 12:
        digits = "0" + digits[3:]
    return digits


@router.get("/payments/mobile-money/operators")
async def list_mobile_money_operators(current_user: dict = Depends(get_current_user)):
    """Supported operators for in-app mobile money direct charge (Airtel / TNM)."""
    result = await get_mobile_money_operators()
    return {
        "success": result.get("success", False),
        "operators": result.get("operators", []),
        "message": result.get("message"),
    }


@router.post("/payments/direct-charge")
async def initiate_direct_charge_payment(
    request: DirectChargeRequest,
    current_user: dict = Depends(get_current_user),
):
    """
    Charge the customer's mobile money wallet in-app (Airtel Money / TNM Mpamba).
    No checkout redirect: the customer approves the prompt on their phone, the
    webhook (or status polling) confirms payment, and bills/pay issues the token
    immediately — fastest path to receiving a token.
    """
    tx = await db.transactions.find_one(
        {"id": request.transaction_id, "user_id": current_user["id"]},
        {"_id": 0},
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
                {"id": request.transaction_id},
                {"$set": {"status": "expired"}},
            )
            raise HTTPException(
                status_code=400,
                detail="Payment session expired. Please create a new transaction.",
            )

    if not PAYCHANGU_SECRET_KEY:
        raise HTTPException(status_code=503, detail="Payment provider is not configured. Contact support.")
    if DEMO_MODE:
        raise HTTPException(
            status_code=503,
            detail="Demo mode cannot issue real utility tokens. Set DEMO_MODE=false and use live PayChangu keys.",
        )

    mobile = _normalize_momo_number(request.mobile)
    if len(mobile) != 10 or not mobile.startswith("0"):
        raise HTTPException(status_code=400, detail="Enter a valid mobile money number, e.g. 0991234567")

    # Resolve operator ref_id (explicit, by short_code, or inferred from prefix)
    operator_ref_id = (request.operator_ref_id or "").strip()
    operators_result = await get_mobile_money_operators()
    operators = operators_result.get("operators", [])
    if not operator_ref_id:
        wanted = (request.operator or "").strip().lower()
        if not wanted:
            # 088/089 → TNM Mpamba; 098/099 → Airtel Money
            wanted = "tnm" if mobile[:3] in ("088", "089") else "airtel"
        for op in operators:
            if wanted in (op.get("short_code") or "").lower() or wanted in (op.get("name") or "").lower():
                operator_ref_id = op.get("ref_id") or ""
                break
    if not operator_ref_id:
        raise HTTPException(
            status_code=503,
            detail=operators_result.get("message") or "Mobile money operators unavailable. Try again or use checkout.",
        )

    charge_total = int(tx.get("total") or calculate_total_with_fee(tx["amount"]))
    name_parts = (current_user.get("full_name") or "").split()

    result = await initiate_direct_charge(
        mobile=mobile,
        operator_ref_id=operator_ref_id,
        amount=charge_total,
        charge_id=tx["reference"],
        email=current_user.get("email") or BUSINESS_EMAIL,
        first_name=name_parts[0] if name_parts else None,
        last_name=name_parts[-1] if len(name_parts) > 1 else None,
    )
    if not result.get("success"):
        raise HTTPException(
            status_code=502,
            detail=result.get("message", "Mobile money charge failed to start"),
        )

    await db.transactions.update_one(
        {"id": request.transaction_id},
        {"$set": {
            "payment_method": "mobile_money_direct",
            "momo_operator_ref_id": operator_ref_id,
            "momo_operator": result.get("operator"),
            "momo_mobile": encrypt_value(mobile),
            "direct_charge_initiated_at": datetime.now(timezone.utc).isoformat(),
        }},
    )

    return {
        "success": True,
        "transaction_id": request.transaction_id,
        "reference": tx["reference"],
        "charge_status": result.get("charge_status", "pending"),
        "operator": result.get("operator"),
        "amount_charged": charge_total,
        "message": "Payment request sent — approve the prompt on your phone to receive your token instantly.",
    }


class BankTransferChargeRequest(BaseModel):
    transaction_id: str


@router.post("/payments/bank-transfer-charge")
async def initiate_bank_transfer_payment(
    request: BankTransferChargeRequest,
    current_user: dict = Depends(get_current_user),
):
    """
    Generate unique bank account details for instant bank transfer (MWK).
    Customer transfers from their bank app; once confirmed, bills/pay runs
    (including MRA tax payments).
    """
    tx = await db.transactions.find_one(
        {"id": request.transaction_id, "user_id": current_user["id"]},
        {"_id": 0},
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
                {"id": request.transaction_id},
                {"$set": {"status": "expired"}},
            )
            raise HTTPException(
                status_code=400,
                detail="Payment session expired. Please create a new transaction.",
            )

    if not PAYCHANGU_SECRET_KEY:
        raise HTTPException(status_code=503, detail="Payment provider is not configured. Contact support.")
    if DEMO_MODE:
        raise HTTPException(
            status_code=503,
            detail="Demo mode cannot issue real payments. Set DEMO_MODE=false and use live PayChangu keys.",
        )

    charge_total = int(tx.get("total") or calculate_total_with_fee(tx["amount"]))
    result = await initiate_bank_transfer_charge(
        amount=charge_total,
        charge_id=tx["reference"],
    )
    if not result.get("success"):
        raise HTTPException(
            status_code=502,
            detail=result.get("message", "Bank transfer setup failed"),
        )

    bank = result["bank_account"]
    await db.transactions.update_one(
        {"id": request.transaction_id},
        {"$set": {
            "payment_method": "bank_transfer_direct",
            "bank_name": bank.get("bank_name"),
            "bank_account_number": encrypt_value(bank.get("account_number", "")),
            "bank_account_name": bank.get("account_name"),
            "bank_transfer_amount": bank.get("amount", charge_total),
            "bank_account_expires_at": bank.get("expires_at"),
            "direct_charge_initiated_at": datetime.now(timezone.utc).isoformat(),
        }},
    )

    return {
        "success": True,
        "transaction_id": request.transaction_id,
        "reference": tx["reference"],
        "charge_status": result.get("charge_status", "pending"),
        "bank_account": bank,
        "amount_charged": charge_total,
        "message": result.get("message"),
    }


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

    from routes.wallet import try_complete_wallet_topup_from_webhook

    if await try_complete_wallet_topup_from_webhook(reference, status):
        return {"received": True, "status": "wallet_topup_completed"}
    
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

    if tx and status:
        status_lower = status.lower()
        if status_lower in ["successful", "success", "completed", "paid", "approved"]:
            await _apply_payment_status_update(tx, status_lower)
            tx = await db.transactions.find_one({"id": tx["id"]}, {"_id": 0}) or tx
        elif status_lower in ["failed", "declined", "cancelled", "canceled", "expired"]:
            await _apply_payment_status_update(tx, status_lower)
            tx = await db.transactions.find_one({"id": tx["id"]}, {"_id": 0}) or tx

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
        if tx_ref.startswith("WAL"):
            from routes.wallet import try_complete_wallet_topup_from_webhook, _finalize_wallet_topup

            topup = await db.wallet_topups.find_one({"reference": tx_ref}, {"_id": 0})
            if topup and status:
                status_lower = status.lower()
                if status_lower in ["successful", "success", "completed", "paid", "approved"]:
                    await try_complete_wallet_topup_from_webhook(tx_ref, status_lower)
                elif topup.get("status") == "pending" and status_lower not in [
                    "failed", "declined", "cancelled", "canceled", "expired",
                ]:
                    await _finalize_wallet_topup(topup["id"], topup["user_id"])
            elif topup and topup.get("status") == "pending":
                await _finalize_wallet_topup(topup["id"], topup["user_id"])

            deep_link = _app_deep_link_url(
                tx_ref=tx_ref,
                status=status or "completed",
            )
            logger.info("Redirecting wallet top-up app-return to deep link: %s", deep_link)
            return _html_payment_redirect(deep_link)

        tx = await db.transactions.find_one({"reference": tx_ref}, {"_id": 0})
    elif transaction_id:
        tx = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})

    if tx and status:
        status_lower = status.lower()
        if status_lower in ["successful", "success", "completed", "paid", "approved"]:
            await _apply_payment_status_update(tx, status_lower)
            tx = await db.transactions.find_one({"id": tx["id"]}, {"_id": 0}) or tx
        elif status_lower in ["failed", "declined", "cancelled", "canceled", "expired"]:
            await _apply_payment_status_update(tx, status_lower)
            tx = await db.transactions.find_one({"id": tx["id"]}, {"_id": 0}) or tx
    elif tx and tx.get("status") in ("pending", "processing", "fulfillment_failed"):
        tx = await _sync_pending_from_paychangu(tx)

    deep_link = _app_deep_link_url(
        tx_ref=tx_ref or (tx.get("reference") if tx else None),
        tx_id=tx["id"] if tx else transaction_id,
        status=status or (tx.get("status") if tx else None),
    )
    logger.info("Redirecting payment app-return to deep link: %s", deep_link)
    return _html_payment_redirect(deep_link)
