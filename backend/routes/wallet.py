"""
Digital Wallet Routes
- Wallet balance management
- Add funds via PayChangu
- Pay from wallet
- Wallet transactions
- Auto top-up settings
"""
import logging
import time
import uuid
from datetime import datetime, timezone
from typing import Optional

import httpx
from fastapi import APIRouter, HTTPException, Depends, Query
from pydantic import BaseModel

router = APIRouter(prefix="/wallet", tags=["Wallet"])
logger = logging.getLogger(__name__)

from utils.database import db
from utils.auth import get_current_user
from utils.config import (
    DEMO_MODE,
    PAYCHANGU_SECRET_KEY,
    PAYCHANGU_BASE_URL,
    IS_PRODUCTION,
    FRONTEND_URL,
    BUSINESS_EMAIL,
    SITE_DISPLAY_NAME,
)
from utils.fees import PLATFORM_FEE_PERCENT, calculate_platform_fee, calculate_total_with_fee
from utils.amount_limits import validate_payment_amount, validate_wallet_amount
from services.paychangu_service import (
    fulfill_utility_purchase,
    verify_payment_by_tx_ref,
    normalize_account_type,
    ensure_collection_in_main_balance,
)
from utils.field_encryption import decrypt_value
from utils.transaction_crypto import prepare_transaction_for_storage

_PAID_STATUSES = {"success", "successful", "completed", "paid", "approved"}

# Models
class AddFundsRequest(BaseModel):
    amount: float
    payment_method: str = "paychangu"

class WalletPayRequest(BaseModel):
    provider_code: str
    account_number: str
    account_type: Optional[str] = None  # e.g. "PRN" or "TPIN" for MRA tax payments
    amount: float
    customer_name: Optional[str] = None  # validated meter/account holder from PayChangu
    # In-app payment PIN (or a token from /security/transaction-pin/verify) —
    # required whenever wallet funds are spent.
    payment_pin: Optional[str] = None
    pin_verification_token: Optional[str] = None

class TransferRequest(BaseModel):
    recipient_phone: str
    amount: float
    note: Optional[str] = None

class AutoTopUpSettings(BaseModel):
    enabled: bool
    threshold: float = 1000
    amount: float = 5000
    payment_method: str = "paychangu"

# Helper functions
async def get_or_create_wallet(user_id: str):
    """Get or create user wallet"""
    wallet = await db.wallets.find_one({"user_id": user_id}, {"_id": 0})
    if not wallet:
        wallet = {
            "id": str(uuid.uuid4()),
            "user_id": user_id,
            "balance": 0.0,
            "currency": "MWK",
            "auto_topup_enabled": False,
            "auto_topup_threshold": 1000,
            "auto_topup_amount": 5000,
            "created_at": datetime.now(timezone.utc).isoformat(),
            "updated_at": datetime.now(timezone.utc).isoformat()
        }
        await db.wallets.insert_one(wallet)
        wallet.pop("_id", None)
    return wallet

async def add_wallet_transaction(user_id: str, txn_type: str, amount: float, 
                                  description: str, reference: str = None,
                                  fee: float = 0):
    """Record wallet transaction"""
    txn = {
        "id": str(uuid.uuid4()),
        "user_id": user_id,
        "type": txn_type,
        "amount": amount,
        "fee": fee,
        "description": description,
        "reference": reference,
        "created_at": datetime.now(timezone.utc).isoformat()
    }
    await db.wallet_transactions.insert_one(txn)
    return txn

# Routes
def _wallet_capabilities() -> dict:
    """User-facing capabilities backed by PayChangu main balance + in-app ledger."""
    return {
        "bill_payments": True,
        "auto_pay": True,
        "qr_payments": True,
        "transfers": True,
    }


def _wallet_funding_info() -> dict:
    """Explain how deposits map to SmartPay's PayChangu operational float."""
    return {
        "provider": "paychangu",
        "pool": "main_balance",
        "status": "active",
        "description": (
            "Your SmartPay balance is held securely and draws from the platform "
            "PayChangu main balance for instant bill payments, auto-pay rules, "
            "and QR code payments."
        ),
        "deposit_flow": (
            "Top-ups are collected via PayChangu checkout and credited to your "
            "wallet; bill payments debit the merchant main balance together with "
            "the operational float."
        ),
    }


@router.get("")
async def get_my_wallet(current_user: dict = Depends(get_current_user)):
    """Get current user's wallet with balance"""
    wallet = await get_or_create_wallet(current_user["id"])
    return {
        **wallet,
        "fee_percent": PLATFORM_FEE_PERCENT,
        "funding": _wallet_funding_info(),
        "capabilities": _wallet_capabilities(),
    }

@router.get("/balance")
async def get_wallet_balance(current_user: dict = Depends(get_current_user)):
    """Get wallet balance only"""
    wallet = await get_or_create_wallet(current_user["id"])
    return {
        "balance": wallet["balance"],
        "currency": wallet["currency"],
        "fee_percent": PLATFORM_FEE_PERCENT
    }

@router.post("/add-funds")
async def add_funds_to_wallet(
    request: AddFundsRequest,
    current_user: dict = Depends(get_current_user)
):
    """Initiate adding funds to wallet (creates pending transaction)"""
    validate_wallet_amount(request.amount)
    
    fee = calculate_platform_fee(request.amount)
    total = calculate_total_with_fee(request.amount)
    
    txn_id = str(uuid.uuid4())
    reference = f"WAL{datetime.now().strftime('%Y%m%d%H%M%S')}{txn_id[:8].upper()}"
    
    pending_txn = {
        "id": txn_id,
        "user_id": current_user["id"],
        "type": "wallet_topup",
        "amount": request.amount,
        "fee": fee,
        "fee_percent": PLATFORM_FEE_PERCENT,
        "total": total,
        "status": "pending",
        "payment_method": request.payment_method,
        "reference": reference,
        "created_at": datetime.now(timezone.utc).isoformat()
    }
    await db.wallet_topups.insert_one(pending_txn)
    
    return {
        "success": True,
        "transaction_id": txn_id,
        "reference": reference,
        "amount": request.amount,
        "fee": fee,
        "fee_percent": PLATFORM_FEE_PERCENT,
        "total": total,
        "message": f"Pay MWK {total:,.0f} (includes {PLATFORM_FEE_PERCENT}% platform fee)"
    }


async def _finalize_wallet_topup(txn_id: str, user_id: str) -> dict:
    """Credit wallet after PayChangu payment is verified (idempotent)."""
    txn = await db.wallet_topups.find_one({
        "id": txn_id,
        "user_id": user_id,
    }, {"_id": 0})

    if not txn:
        raise HTTPException(status_code=404, detail="Top-up not found")

    if txn.get("status") == "completed":
        wallet = await get_or_create_wallet(user_id)
        return {
            "success": True,
            "status": "completed",
            "new_balance": wallet.get("balance", 0),
            "amount": txn["amount"],
            "reference": txn.get("reference"),
            "message": "Top-up already completed",
        }

    if txn.get("status") != "pending":
        raise HTTPException(status_code=400, detail="Top-up is not pending")

    if not DEMO_MODE and PAYCHANGU_SECRET_KEY:
        verification = await verify_payment_by_tx_ref(txn.get("reference", ""))
        status = str(verification.get("paychangu_status", "")).lower()
        if not verification.get("success") or status not in _PAID_STATUSES:
            return {
                "success": False,
                "status": "pending",
                "message": "Payment not confirmed yet. Complete payment and try again.",
            }

    claimed = await db.atomic_set_status("wallet_topups", txn_id, "pending", "completed")
    if not claimed:
        wallet = await get_or_create_wallet(user_id)
        return {
            "success": True,
            "status": "completed",
            "new_balance": wallet.get("balance", 0),
            "amount": txn["amount"],
            "reference": txn.get("reference"),
            "message": "Top-up already processed",
        }

    topup_total = float(txn.get("total") or calculate_total_with_fee(txn["amount"]))
    await ensure_collection_in_main_balance(topup_total)

    await get_or_create_wallet(user_id)
    new_balance = await db.atomic_balance_delta(
        "wallets", user_id, float(txn["amount"])
    )

    await add_wallet_transaction(
        user_id, "credit", txn["amount"],
        f"Wallet top-up via {txn.get('payment_method', 'paychangu')} "
        f"(PayChangu main balance pool)",
        txn.get("reference"), txn.get("fee", 0),
    )

    return {
        "success": True,
        "status": "completed",
        "new_balance": new_balance,
        "amount": txn["amount"],
        "reference": txn.get("reference"),
        "message": f"Added MWK {txn['amount']:,.0f} to wallet.",
    }


@router.post("/add-funds/{txn_id}/initiate")
async def initiate_wallet_topup_payment(
    txn_id: str,
    client: Optional[str] = Query(
        None,
        description="Set to app for Flutter/mobile (HTTPS app-return → myutilities:// deep link)",
    ),
    current_user: dict = Depends(get_current_user),
):
    """Create PayChangu checkout for a pending wallet top-up."""
    txn = await db.wallet_topups.find_one({
        "id": txn_id,
        "user_id": current_user["id"],
        "status": "pending",
    }, {"_id": 0})

    if not txn:
        raise HTTPException(status_code=404, detail="Pending top-up not found")

    if txn.get("payment_url"):
        return {
            "success": True,
            "payment_url": txn["payment_url"],
            "checkout_url": txn["payment_url"],
            "reference": txn["reference"],
            "transaction_id": txn_id,
        }

    if not PAYCHANGU_SECRET_KEY:
        if IS_PRODUCTION:
            raise HTTPException(status_code=503, detail="Payment provider is not configured.")
        raise HTTPException(
            status_code=503,
            detail="PayChangu is not configured. Set PAYCHANGU_SECRET_KEY for live top-ups.",
        )

    if DEMO_MODE:
        raise HTTPException(
            status_code=503,
            detail="Demo mode cannot open live PayChangu checkout. Set DEMO_MODE=false for real top-ups.",
        )

    from routes.transactions import _paychangu_browser_urls

    pay_return, pay_cancel = _paychangu_browser_urls(txn["reference"], client=client)
    charge_total = int(txn.get("total") or calculate_total_with_fee(txn["amount"]))
    full_name = current_user.get("full_name") or "Customer"
    name_parts = full_name.split()

    payload = {
        "amount": str(charge_total),
        "currency": "MWK",
        "email": current_user.get("email") or BUSINESS_EMAIL,
        "first_name": name_parts[0] if name_parts else "Customer",
        "last_name": name_parts[-1] if name_parts else "User",
        "callback_url": pay_return,
        "return_url": pay_cancel,
        "tx_ref": txn["reference"],
        "customization": {
            "title": SITE_DISPLAY_NAME,
            "description": f"SmartPay Wallet top-up — MWK {txn['amount']:,.0f}",
        },
        "meta": {
            "wallet_topup_id": txn_id,
            "user_id": current_user["id"],
            "topup_amount_mwk": int(txn["amount"]),
            "platform_fee_mwk": int(txn.get("fee") or calculate_platform_fee(txn["amount"])),
            "total_charged_mwk": charge_total,
            "type": "wallet_topup",
        },
    }

    try:
        call_started = time.perf_counter()
        async with httpx.AsyncClient() as http_client:
            response = await http_client.post(
                f"{PAYCHANGU_BASE_URL}/payment",
                json=payload,
                headers={
                    "Authorization": f"Bearer {PAYCHANGU_SECRET_KEY}",
                    "Content-Type": "application/json",
                    "Accept": "application/json",
                },
                timeout=30.0,
            )
        call_ms = (time.perf_counter() - call_started) * 1000
        logger.info(
            "PayChangu wallet top-up /payment call %.0fms (status %s) ref %s",
            call_ms,
            response.status_code,
            txn["reference"],
        )

        if response.status_code not in (200, 201):
            logger.error("PayChangu wallet top-up error: %s", response.text)
            raise HTTPException(status_code=response.status_code, detail="Payment initiation failed")

        data = response.json()
        payment_url = (
            data.get("data", {}).get("checkout_url")
            or data.get("data", {}).get("link")
            or data.get("link")
        )
        if not payment_url:
            raise HTTPException(status_code=500, detail="No payment URL received")

        await db.wallet_topups.update_one(
            {"id": txn_id},
            {"$set": {"payment_url": payment_url, "updated_at": datetime.now(timezone.utc).isoformat()}},
        )

        return {
            "success": True,
            "payment_url": payment_url,
            "checkout_url": payment_url,
            "reference": txn["reference"],
            "transaction_id": txn_id,
            "total": charge_total,
            "message": "Redirecting to PayChangu…",
        }
    except httpx.TimeoutException:
        raise HTTPException(status_code=504, detail="Payment service timeout")
    except httpx.RequestError as e:
        logger.error("PayChangu wallet top-up request error: %s", e)
        raise HTTPException(status_code=500, detail="Payment service unavailable")


@router.get("/add-funds/{txn_id}/status")
async def wallet_topup_status(
    txn_id: str,
    sync: bool = Query(False, description="Verify with PayChangu and credit wallet if paid"),
    current_user: dict = Depends(get_current_user),
):
    """Poll wallet top-up status; optionally sync from PayChangu."""
    txn = await db.wallet_topups.find_one({
        "id": txn_id,
        "user_id": current_user["id"],
    }, {"_id": 0})

    if not txn:
        raise HTTPException(status_code=404, detail="Top-up not found")

    if sync and txn.get("status") == "pending":
        result = await _finalize_wallet_topup(txn_id, current_user["id"])
        if result.get("success") and result.get("status") == "completed":
            return result
        txn = await db.wallet_topups.find_one({"id": txn_id, "user_id": current_user["id"]}, {"_id": 0}) or txn

    return {
        "success": True,
        "status": txn.get("status", "pending"),
        "transaction_id": txn_id,
        "reference": txn.get("reference"),
        "amount": txn.get("amount"),
        "total": txn.get("total"),
        "fee": txn.get("fee"),
    }


@router.get("/add-funds/status/ref/{reference}")
async def wallet_topup_status_by_reference(
    reference: str,
    sync: bool = Query(True),
    current_user: dict = Depends(get_current_user),
):
    """Sync wallet top-up by PayChangu reference (WAL…). Used after deep-link return."""
    txn = await db.wallet_topups.find_one({
        "reference": reference,
        "user_id": current_user["id"],
    }, {"_id": 0})

    if not txn:
        raise HTTPException(status_code=404, detail="Top-up not found")

    if sync and txn.get("status") == "pending":
        result = await _finalize_wallet_topup(txn["id"], current_user["id"])
        return result

    wallet = await get_or_create_wallet(current_user["id"])
    return {
        "success": txn.get("status") == "completed",
        "status": txn.get("status", "pending"),
        "transaction_id": txn["id"],
        "reference": reference,
        "amount": txn.get("amount"),
        "new_balance": wallet.get("balance"),
    }


async def try_complete_wallet_topup_from_webhook(reference: str, paychangu_status: str) -> bool:
    """Called from PayChangu webhook when reference is a wallet top-up (WAL…)."""
    if not reference.startswith("WAL"):
        return False
    txn = await db.wallet_topups.find_one({"reference": reference, "status": "pending"}, {"_id": 0})
    if not txn:
        return False
    if str(paychangu_status).lower() not in _PAID_STATUSES:
        return False
    await _finalize_wallet_topup(txn["id"], txn["user_id"])
    return True

@router.post("/add-funds/{txn_id}/complete")
async def complete_wallet_topup(
    txn_id: str,
    current_user: dict = Depends(get_current_user)
):
    """Complete wallet top-up after PayChangu payment is confirmed."""
    result = await _finalize_wallet_topup(txn_id, current_user["id"])
    if not result.get("success"):
        raise HTTPException(status_code=402, detail=result.get("message", "Payment not confirmed"))
    return result

@router.post("/pay")
async def pay_from_wallet(
    request: WalletPayRequest,
    current_user: dict = Depends(get_current_user)
):
    """Pay for utility directly from wallet balance (issues real token via PayChangu bills/pay).

    Requires the in-app payment PIN: spending funded wallet balance is a
    one-tap action, so the PIN is the second factor.
    """
    from routes.security import require_transaction_pin

    await require_transaction_pin(
        current_user["id"],
        pin=request.payment_pin,
        verification_token=request.pin_verification_token,
    )

    await validate_payment_amount(
        current_user["id"],
        request.amount,
        provider_code=request.provider_code,
    )

    wallet = await get_or_create_wallet(current_user["id"])
    
    fee = calculate_platform_fee(request.amount)
    total = calculate_total_with_fee(request.amount)

    txn_id = str(uuid.uuid4())
    reference = f"WP{datetime.now().strftime('%Y%m%d%H%M%S')}{txn_id[:8].upper()}"

    # Reserve funds atomically BEFORE issuing the token. The DB only debits when
    # the balance stays non-negative, so concurrent requests cannot double-spend.
    new_balance = await db.atomic_balance_delta(
        "wallets", current_user["id"], -total, require_non_negative=True
    )
    if new_balance is None:
        raise HTTPException(
            status_code=400,
            detail=f"Insufficient balance. Need MWK {total:,.0f} (includes {PLATFORM_FEE_PERCENT}% fee), have MWK {wallet['balance']:,.0f}"
        )

    account_type = normalize_account_type(request.provider_code, request.account_type)
    holder_name = (request.customer_name or "").strip() or current_user.get("full_name")
    plain_account = decrypt_value(request.account_number) or (request.account_number or "").strip()
    if not plain_account or plain_account.startswith("enc:v1:"):
        await db.atomic_balance_delta("wallets", current_user["id"], total)
        raise HTTPException(status_code=400, detail="Invalid meter/account number")

    try:
        # Wallet funds are already on the SmartPay ledger. Do not wait minutes
        # for a checkout collection to settle — that exceeds nginx's proxy
        # timeout and the browser only sees a generic 504 "server error".
        fulfillment = await fulfill_utility_purchase(
            provider_code=request.provider_code,
            account_number=plain_account,
            amount=request.amount,
            reference=reference,
            customer_name=holder_name,
            account_type=account_type,
            wait_for_settlement=False,
        )
    except Exception:
        # Refund the reserved amount if the provider call blows up.
        await db.atomic_balance_delta("wallets", current_user["id"], total)
        logger.exception("Wallet pay fulfillment failed for %s", reference)
        raise HTTPException(
            status_code=502,
            detail="Could not complete payment with the provider. Your wallet was not charged.",
        )

    if not fulfillment.get("success"):
        # Provider did not confirm the bill payment — refund the reservation.
        await db.atomic_balance_delta("wallets", current_user["id"], total)
        raise HTTPException(
            status_code=502,
            detail=fulfillment.get("message", "Could not complete payment with provider"),
        )

    token = fulfillment.get("token")

    transaction = prepare_transaction_for_storage({
        "id": txn_id,
        "user_id": current_user["id"],
        "provider_code": request.provider_code,
        "account_number": plain_account,
        "account_type": account_type,
        "amount": request.amount,
        "fee": fee,
        "fee_percent": PLATFORM_FEE_PERCENT,
        "total": total,
        "status": "success",
        "token": token,
        "token_units": fulfillment.get("token_units"),
        "bill_fulfilled": True,
        "reference": reference,
        "payment_method": "wallet",
        "customer_name": holder_name,
        "currency": "MWK",
        "created_at": datetime.now(timezone.utc).isoformat(),
        "completed_at": datetime.now(timezone.utc).isoformat()
    })
    await db.transactions.insert_one(transaction)
    
    await add_wallet_transaction(
        current_user["id"], "debit", total,
        f"Payment for {request.provider_code} - {plain_account}",
        reference, fee
    )
    
    await db.notifications.insert_one({
        "id": str(uuid.uuid4()),
        "user_id": current_user["id"],
        "title": "Token Ready" if token else "Payment Confirmed",
        "message": (
            f"Paid MWK {request.amount:,.0f} for {request.provider_code}. Token: {token[:12]}..."
            if token else
            f"Paid MWK {request.amount:,.0f} for {request.provider_code}. Payment confirmed."
        ),
        "type": "payment_success",
        "data": {"transaction_id": txn_id, "token": token},
        "read": False,
        "created_at": datetime.now(timezone.utc).isoformat()
    })
    
    return {
        "success": True,
        "transaction_id": txn_id,
        "token": token,
        "token_units": transaction["token_units"],
        "amount": request.amount,
        "fee": fee,
        "fee_percent": PLATFORM_FEE_PERCENT,
        "total": total,
        "new_balance": new_balance,
        "reference": reference,
        "message": f"Payment successful! Token: {token}" if token else "Payment successful!"
    }

@router.post("/transfer")
async def transfer_to_user(
    request: TransferRequest,
    current_user: dict = Depends(get_current_user)
):
    """Transfer funds to another user's wallet"""
    validate_wallet_amount(request.amount)
    
    # Normalize phone number
    recipient_phone = request.recipient_phone.strip()
    if not recipient_phone.startswith("+"):
        recipient_phone = "+265" + recipient_phone.lstrip("0")
    
    recipient = await db.users.find_one({"phone": recipient_phone}, {"_id": 0})
    if not recipient:
        raise HTTPException(status_code=404, detail="Recipient not found. Make sure they have an account.")
    
    if recipient["id"] == current_user["id"]:
        raise HTTPException(status_code=400, detail="Cannot transfer to yourself")
    
    fee = calculate_platform_fee(request.amount)
    total = calculate_total_with_fee(request.amount)
    
    sender_wallet = await get_or_create_wallet(current_user["id"])

    # Atomic debit that only applies while the balance stays non-negative.
    sender_balance = await db.atomic_balance_delta(
        "wallets", current_user["id"], -total, require_non_negative=True
    )
    if sender_balance is None:
        raise HTTPException(
            status_code=400, 
            detail=f"Insufficient balance. Need MWK {total:,.0f}, have MWK {sender_wallet['balance']:,.0f}"
        )

    # Add to recipient (they receive the full amount, no fee deducted)
    await get_or_create_wallet(recipient["id"])
    await db.atomic_balance_delta("wallets", recipient["id"], float(request.amount))

    reference = f"TRF{datetime.now().strftime('%Y%m%d%H%M%S')}{str(uuid.uuid4())[:6].upper()}"
    
    await add_wallet_transaction(
        current_user["id"], "debit", total,
        f"Transfer to {recipient['full_name']} ({request.recipient_phone})" + (f": {request.note}" if request.note else ""),
        reference, fee
    )
    
    await add_wallet_transaction(
        recipient["id"], "credit", request.amount,
        f"Transfer from {current_user['full_name']}",
        reference, 0
    )
    
    # Notify recipient
    await db.notifications.insert_one({
        "id": str(uuid.uuid4()),
        "user_id": recipient["id"],
        "title": "Money Received",
        "message": f"You received MWK {request.amount:,.0f} from {current_user['full_name']}",
        "type": "transfer_received",
        "data": {"amount": request.amount, "from": current_user["full_name"]},
        "read": False,
        "created_at": datetime.now(timezone.utc).isoformat()
    })
    
    return {
        "success": True,
        "amount": request.amount,
        "fee": fee,
        "fee_percent": PLATFORM_FEE_PERCENT,
        "total": total,
        "recipient": recipient["full_name"],
        "new_balance": sender_balance,
        "reference": reference
    }

@router.get("/transactions")
async def get_wallet_transactions(
    limit: int = 50,
    current_user: dict = Depends(get_current_user)
):
    """Get wallet transaction history"""
    transactions = await db.wallet_transactions.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("created_at", -1).limit(limit).to_list(limit)
    
    return transactions

@router.put("/auto-topup")
async def update_auto_topup(
    settings: AutoTopUpSettings,
    current_user: dict = Depends(get_current_user)
):
    """Update auto top-up settings"""
    await get_or_create_wallet(current_user["id"])
    await db.wallets.update_one(
        {"user_id": current_user["id"]},
        {"$set": {
            "auto_topup_enabled": settings.enabled,
            "auto_topup_threshold": settings.threshold,
            "auto_topup_amount": settings.amount,
            "auto_topup_method": settings.payment_method,
            "updated_at": datetime.now(timezone.utc).isoformat()
        }}
    )
    
    return {"success": True, "message": "Auto top-up settings updated"}

# Export for initialization (compatibility with server.py)
def init_router(database=None, auth_dependency=None, fee_percent=4.0):
    """Initialize router - for compatibility with server.py"""
    global PLATFORM_FEE_PERCENT
    PLATFORM_FEE_PERCENT = fee_percent
    return router
