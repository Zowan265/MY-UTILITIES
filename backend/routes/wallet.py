"""
Digital Wallet Routes
- Wallet balance management
- Add funds, withdraw
- Wallet transactions
- Auto top-up settings
"""
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from typing import Optional, List
from datetime import datetime, timezone
import uuid

router = APIRouter(prefix="/wallet", tags=["Wallet"])

# Models
class AddFundsRequest(BaseModel):
    amount: float
    payment_method: str = "paychangu"  # paychangu, mobile_money, bank

class TransferRequest(BaseModel):
    recipient_phone: str
    amount: float
    note: Optional[str] = None

class AutoTopUpSettings(BaseModel):
    enabled: bool
    threshold: float = 1000  # Top up when below this
    amount: float = 5000  # Amount to top up
    payment_method: str = "paychangu"

# Dependency injection placeholders (will be set from main server)
db = None
get_current_user = None
TRANSACTION_FEE_PERCENT = 4.0

def init_router(database, auth_dependency, fee_percent=4.0):
    global db, get_current_user, TRANSACTION_FEE_PERCENT
    db = database
    get_current_user = auth_dependency
    TRANSACTION_FEE_PERCENT = fee_percent
    return router

# Helper functions
async def get_wallet(user_id: str):
    """Get or create user wallet"""
    wallet = await db.wallets.find_one({"user_id": user_id}, {"_id": 0})
    if not wallet:
        wallet = {
            "id": str(uuid.uuid4()),
            "user_id": user_id,
            "balance": 0.0,
            "currency": "MWK",
            "points": 0,
            "total_earned_points": 0,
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
                                  fee: float = 0, points_earned: int = 0):
    """Record wallet transaction"""
    txn = {
        "id": str(uuid.uuid4()),
        "user_id": user_id,
        "type": txn_type,  # credit, debit, fee, points_redemption
        "amount": amount,
        "fee": fee,
        "points_earned": points_earned,
        "description": description,
        "reference": reference,
        "created_at": datetime.now(timezone.utc).isoformat()
    }
    await db.wallet_transactions.insert_one(txn)
    return txn

# Routes
@router.get("")
async def get_my_wallet(current_user: dict = Depends(lambda: get_current_user)):
    """Get current user's wallet"""
    wallet = await get_wallet(current_user["id"])
    return wallet

@router.get("/balance")
async def get_wallet_balance(current_user: dict = Depends(lambda: get_current_user)):
    """Get wallet balance only"""
    wallet = await get_wallet(current_user["id"])
    return {
        "balance": wallet["balance"],
        "points": wallet["points"],
        "currency": wallet["currency"]
    }

@router.post("/add-funds")
async def add_funds_to_wallet(
    request: AddFundsRequest,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Initiate adding funds to wallet"""
    if request.amount < 100:
        raise HTTPException(status_code=400, detail="Minimum amount is MWK 100")
    
    # Calculate fee
    fee = round(request.amount * (TRANSACTION_FEE_PERCENT / 100), 2)
    total = request.amount + fee
    
    # Create pending transaction
    txn_id = str(uuid.uuid4())
    reference = f"WAL{datetime.now().strftime('%Y%m%d%H%M%S')}{txn_id[:8].upper()}"
    
    pending_txn = {
        "id": txn_id,
        "user_id": current_user["id"],
        "type": "wallet_topup",
        "amount": request.amount,
        "fee": fee,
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
        "total": total,
        "message": f"Pay MWK {total:,.0f} (includes {TRANSACTION_FEE_PERCENT}% fee)"
    }

@router.post("/add-funds/{txn_id}/complete")
async def complete_wallet_topup(
    txn_id: str,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Complete wallet top-up after payment"""
    txn = await db.wallet_topups.find_one({
        "id": txn_id, 
        "user_id": current_user["id"],
        "status": "pending"
    }, {"_id": 0})
    
    if not txn:
        raise HTTPException(status_code=404, detail="Transaction not found")
    
    # Update wallet balance
    wallet = await get_wallet(current_user["id"])
    new_balance = wallet["balance"] + txn["amount"]
    
    # Calculate reward points (1 point per 100 MWK)
    points_earned = int(txn["amount"] / 100)
    new_points = wallet["points"] + points_earned
    new_total_points = wallet.get("total_earned_points", 0) + points_earned
    
    await db.wallets.update_one(
        {"user_id": current_user["id"]},
        {"$set": {
            "balance": new_balance,
            "points": new_points,
            "total_earned_points": new_total_points,
            "updated_at": datetime.now(timezone.utc).isoformat()
        }}
    )
    
    # Mark topup as complete
    await db.wallet_topups.update_one(
        {"id": txn_id},
        {"$set": {"status": "completed", "completed_at": datetime.now(timezone.utc).isoformat()}}
    )
    
    # Record wallet transaction
    await add_wallet_transaction(
        current_user["id"], "credit", txn["amount"],
        f"Wallet top-up via {txn['payment_method']}",
        txn["reference"], txn["fee"], points_earned
    )
    
    return {
        "success": True,
        "new_balance": new_balance,
        "points_earned": points_earned,
        "total_points": new_points,
        "message": f"Added MWK {txn['amount']:,.0f} to wallet. Earned {points_earned} points!"
    }

@router.post("/pay")
async def pay_from_wallet(
    provider_code: str,
    account_number: str,
    amount: float,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Pay for utility directly from wallet"""
    wallet = await get_wallet(current_user["id"])
    
    # Calculate fee
    fee = round(amount * (TRANSACTION_FEE_PERCENT / 100), 2)
    total = amount + fee
    
    if wallet["balance"] < total:
        raise HTTPException(
            status_code=400, 
            detail=f"Insufficient balance. Need MWK {total:,.0f}, have MWK {wallet['balance']:,.0f}"
        )
    
    # Deduct from wallet
    new_balance = wallet["balance"] - total
    
    # Calculate points (1 per 100 MWK)
    points_earned = int(amount / 100)
    new_points = wallet["points"] + points_earned
    
    await db.wallets.update_one(
        {"user_id": current_user["id"]},
        {"$set": {
            "balance": new_balance,
            "points": new_points,
            "total_earned_points": wallet.get("total_earned_points", 0) + points_earned,
            "updated_at": datetime.now(timezone.utc).isoformat()
        }}
    )
    
    # Generate token
    import random
    token = ''.join([str(random.randint(0, 9)) for _ in range(20)])
    
    # Create transaction record
    txn_id = str(uuid.uuid4())
    reference = f"WP{datetime.now().strftime('%Y%m%d%H%M%S')}{txn_id[:8].upper()}"
    
    transaction = {
        "id": txn_id,
        "user_id": current_user["id"],
        "provider_code": provider_code,
        "account_number": account_number,
        "amount": amount,
        "fee": fee,
        "total": total,
        "status": "success",
        "token": token,
        "token_units": round(amount / 50, 2),
        "reference": reference,
        "payment_method": "wallet",
        "created_at": datetime.now(timezone.utc).isoformat(),
        "completed_at": datetime.now(timezone.utc).isoformat()
    }
    await db.transactions.insert_one(transaction)
    
    # Record wallet transaction
    await add_wallet_transaction(
        current_user["id"], "debit", total,
        f"Payment for {provider_code} - {account_number}",
        reference, fee, points_earned
    )
    
    return {
        "success": True,
        "transaction_id": txn_id,
        "token": token,
        "token_units": transaction["token_units"],
        "amount": amount,
        "fee": fee,
        "total": total,
        "new_balance": new_balance,
        "points_earned": points_earned,
        "reference": reference
    }

@router.post("/transfer")
async def transfer_to_user(
    request: TransferRequest,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Transfer funds to another user"""
    if request.amount < 100:
        raise HTTPException(status_code=400, detail="Minimum transfer is MWK 100")
    
    # Find recipient
    recipient = await db.users.find_one({"phone": request.recipient_phone}, {"_id": 0})
    if not recipient:
        raise HTTPException(status_code=404, detail="Recipient not found")
    
    if recipient["id"] == current_user["id"]:
        raise HTTPException(status_code=400, detail="Cannot transfer to yourself")
    
    # Calculate fee
    fee = round(request.amount * (TRANSACTION_FEE_PERCENT / 100), 2)
    total = request.amount + fee
    
    sender_wallet = await get_wallet(current_user["id"])
    if sender_wallet["balance"] < total:
        raise HTTPException(status_code=400, detail="Insufficient balance")
    
    # Deduct from sender
    await db.wallets.update_one(
        {"user_id": current_user["id"]},
        {"$inc": {"balance": -total}}
    )
    
    # Add to recipient
    recipient_wallet = await get_wallet(recipient["id"])
    await db.wallets.update_one(
        {"user_id": recipient["id"]},
        {"$inc": {"balance": request.amount}}
    )
    
    # Record transactions
    reference = f"TRF{datetime.now().strftime('%Y%m%d%H%M%S')}"
    
    await add_wallet_transaction(
        current_user["id"], "debit", total,
        f"Transfer to {recipient['full_name']} ({request.recipient_phone})",
        reference, fee, 0
    )
    
    await add_wallet_transaction(
        recipient["id"], "credit", request.amount,
        f"Transfer from {current_user['full_name']}",
        reference, 0, 0
    )
    
    return {
        "success": True,
        "amount": request.amount,
        "fee": fee,
        "recipient": recipient["full_name"],
        "new_balance": sender_wallet["balance"] - total
    }

@router.get("/transactions")
async def get_wallet_transactions(
    limit: int = 50,
    current_user: dict = Depends(lambda: get_current_user)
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
    current_user: dict = Depends(lambda: get_current_user)
):
    """Update auto top-up settings"""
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
