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
from fastapi import APIRouter, HTTPException, Depends, Request
from fastapi.responses import RedirectResponse

from models.schemas import Transaction, TransactionCreate
from utils.database import db
from utils.auth import get_current_user, generate_token
from utils.config import (
    PAYMENT_TIMEOUT_MINUTES,
    PAYCHANGU_SECRET_KEY,
    PAYCHANGU_BASE_URL,
    PAYCHANGU_WEBHOOK_SECRET,
    DEMO_MODE,
    IS_PRODUCTION,
    FRONTEND_URL,
    BACKEND_URL,
)
from utils.paychangu_webhook import verify_signature, parse_payment_status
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
    
    transaction = Transaction(
        user_id=current_user["id"],
        provider_code=tx.provider_code,
        account_number=tx.account_number,
        amount=tx.amount,
        package_name=tx.package_name,
        expires_at=expires_at
    )
    
    tx_dict = transaction.model_dump()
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


@router.get("/transactions/status/{tx_id}")
async def get_transaction_status_public(tx_id: str):
    """Get transaction status (public - for payment callbacks)"""
    tx = await db.transactions.find_one({"id": tx_id}, {"_id": 0})
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")
    
    plain = decrypt_transaction_for_api(tx)
    return {
        "id": plain["id"],
        "status": plain["status"],
        "token": plain.get("token"),
        "token_units": plain.get("token_units"),
        "provider_code": plain["provider_code"],
        "account_number": plain["account_number"],
        "amount": plain["amount"],
        "reference": plain["reference"],
        "completed_at": plain.get("completed_at")
    }


# ============== PAYMENT ENDPOINTS ==============

@router.get("/payments/status/{transaction_id}")
async def get_payment_status(
    transaction_id: str,
    current_user: dict = Depends(get_current_user)
):
    """Get payment status and remaining time"""
    tx = await db.transactions.find_one(
        {"id": transaction_id, "user_id": current_user["id"]},
        {"_id": 0}
    )
    
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")
    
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
                {"$set": {"status": "expired"}}
            )
        else:
            remaining_seconds = int((expires - now).total_seconds())
    
    return {
        "transaction_id": transaction_id,
        "status": "expired" if is_expired else tx["status"],
        "remaining_seconds": remaining_seconds,
        "is_expired": is_expired,
        "payment_expires_at": payment_expires_at
    }


@router.post("/payments/initiate")
async def initiate_payment(
    transaction_id: str,
    current_user: dict = Depends(get_current_user)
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
        logger.info(f"Using DEMO MODE for payment: {transaction_id}")
        token = generate_token()
        token_units = tx["amount"] / 50
        
        update_data = {
            "status": "success",
            "token": token,
            "token_units": round(token_units, 2),
            "completed_at": datetime.now(timezone.utc).isoformat(),
            "demo_mode": True
        }
        
        if provider and provider.get("type") == "tv":
            update_data["expires_at"] = (datetime.now(timezone.utc) + timedelta(days=30)).isoformat()
        
        await db.transactions.update_one(
            {"id": transaction_id},
            {"$set": update_data}
        )
        
        await save_meter_number(current_user["id"], tx, provider)
        
        updated_tx = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
        return {
            "success": True,
            "message": "Payment processed (Demo Mode)",
            "transaction": Transaction(**updated_tx),
            "demo_mode": True
        }
    
    try:
        frontend_url = FRONTEND_URL
        backend_url = BACKEND_URL or frontend_url

        if not frontend_url:
            raise HTTPException(status_code=500, detail="FRONTEND_URL environment variable not configured")
        
        payload = {
            "amount": str(int(tx["amount"])),
            "currency": "MWK",
            "email": current_user.get("email") or f"{current_user['phone'].replace('+', '')}@myutilities.mw",
            "first_name": current_user.get("full_name", "Customer").split()[0] if current_user.get("full_name") else "Customer",
            "last_name": current_user.get("full_name", "User").split()[-1] if current_user.get("full_name") else "User",
            "callback_url": f"{backend_url}/api/webhook/paychangu",
            "return_url": f"{frontend_url}/payment/callback?tx={transaction_id}",
            "tx_ref": tx["reference"],
            "customization": {
                "title": "My Utilities",
                "description": description
            },
            "meta": {
                "transaction_id": transaction_id,
                "provider": tx["provider_code"],
                "account_number": tx["account_number"],
                "user_id": current_user["id"]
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
    
    status_map = {
        "successful": "success",
        "success": "success",
        "completed": "success",
        "approved": "success",
        "failed": "failed",
        "declined": "failed",
        "cancelled": "failed",
        "pending": "pending"
    }
    
    new_status = status_map.get(status, "pending")
    
    tx = await db.transactions.find_one({"reference": reference}, {"_id": 0})
    if tx:
        update_data = {"status": new_status}
        
        if new_status == "success":
            token = generate_token()
            token_units = round(tx["amount"] / 50, 2)
            
            update_data["token"] = token
            update_data["token_units"] = token_units
            update_data["completed_at"] = datetime.now(timezone.utc).isoformat()
            
            provider = await db.providers.find_one({"code": tx["provider_code"]}, {"_id": 0})
            if provider and provider.get("type") == "tv":
                update_data["expires_at"] = (datetime.now(timezone.utc) + timedelta(days=30)).isoformat()
            
            await save_meter_number(tx["user_id"], tx, provider)
            
            await create_notification(
                user_id=tx["user_id"],
                title="Payment Successful",
                message=f"Your {tx['provider_code']} payment of MWK {tx['amount']:,.0f} was successful. Token: {token[:10]}...",
                notification_type="payment_success",
                data={
                    "transaction_id": tx["id"],
                    "provider_code": tx["provider_code"],
                    "amount": tx["amount"],
                    "token": token
                }
            )
        elif new_status == "failed":
            await create_notification(
                user_id=tx["user_id"],
                title="Payment Failed",
                message=f"Your {tx['provider_code']} payment of MWK {tx['amount']:,.0f} failed. Please try again.",
                notification_type="payment_failed",
                data={
                    "transaction_id": tx["id"],
                    "provider_code": tx["provider_code"],
                    "amount": tx["amount"]
                }
            )
        
        await db.transactions.update_one({"reference": reference}, {"$set": update_data})
    
    return {"received": True, "status": new_status}


@router.get("/payment/return")
async def payment_return_get(
    request: Request,
    tx_ref: Optional[str] = None,
    status: Optional[str] = None,
    transaction_id: Optional[str] = None
):
    """Handle GET redirect from PayChangu"""
    logger.info(f"Payment return GET - tx_ref: {tx_ref}, status: {status}, transaction_id: {transaction_id}")
    logger.info(f"Query params: {dict(request.query_params)}")
    
    tx = None
    if tx_ref:
        tx = await db.transactions.find_one({"reference": tx_ref}, {"_id": 0})
    elif transaction_id:
        tx = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
    
    if tx and status:
        status_lower = status.lower()
        if status_lower in ["successful", "success", "completed"]:
            if tx["status"] == "pending":
                update_data = {
                    "status": "success",
                    "token": generate_token(),
                    "token_units": round(tx["amount"] / 50, 2),
                    "completed_at": datetime.now(timezone.utc).isoformat()
                }
                await db.transactions.update_one({"id": tx["id"]}, {"$set": update_data})
                tx = await db.transactions.find_one({"id": tx["id"]}, {"_id": 0})
    
    frontend_url = os.environ.get('FRONTEND_URL', "http://localhost:3000")
    tx_id = tx["id"] if tx else (transaction_id or "")
    tx_status = tx["status"] if tx else (status or 'unknown')
    redirect_url = f"{frontend_url}/payment/callback?tx={tx_id}&status={tx_status}"
    
    logger.info(f"Redirecting to: {redirect_url}")
    return RedirectResponse(url=redirect_url, status_code=302)
