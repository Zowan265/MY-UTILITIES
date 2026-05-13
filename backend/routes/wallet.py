"""
Digital Wallet Routes
- Wallet balance management
- Add funds via PayChangu
- Pay from wallet
- Wallet transactions
- Auto top-up settings
"""
from fastapi import APIRouter, HTTPException, Depends
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from pydantic import BaseModel
from typing import Optional
from datetime import datetime, timezone
import uuid
import random
import os
from motor.motor_asyncio import AsyncIOMotorClient
from jose import jwt, JWTError

router = APIRouter(prefix="/wallet", tags=["Wallet"])

# Get database connection
mongo_url = os.environ.get('MONGO_URL', 'mongodb://localhost:27017')
client = AsyncIOMotorClient(mongo_url)
db = client[os.environ.get('DB_NAME', 'test_database')]

# JWT Config
JWT_SECRET = os.environ.get('JWT_SECRET', 'myutilities_secret_key_2024')
JWT_ALGORITHM = "HS256"

# Platform Fee Configuration
PLATFORM_FEE_PERCENT = 4.0  # 4% fee deducted from payments
REWARDS_PERCENT = 2.0  # 2% rewards (2 points per K1)

security = HTTPBearer(auto_error=False)

# Models
class AddFundsRequest(BaseModel):
    amount: float
    payment_method: str = "paychangu"

class WalletPayRequest(BaseModel):
    provider_code: str
    account_number: str
    amount: float

class TransferRequest(BaseModel):
    recipient_phone: str
    amount: float
    note: Optional[str] = None

class AutoTopUpSettings(BaseModel):
    enabled: bool
    threshold: float = 1000
    amount: float = 5000
    payment_method: str = "paychangu"

# Auth dependency
async def get_current_user(credentials: HTTPAuthorizationCredentials = Depends(security)):
    if not credentials:
        raise HTTPException(status_code=401, detail="Not authenticated")
    try:
        payload = jwt.decode(credentials.credentials, JWT_SECRET, algorithms=[JWT_ALGORITHM])
        user_id = payload.get("sub")
        if not user_id:
            raise HTTPException(status_code=401, detail="Invalid token")
        user = await db.users.find_one({"id": user_id}, {"_id": 0})
        if not user:
            raise HTTPException(status_code=401, detail="User not found")
        return user
    except JWTError:
        raise HTTPException(status_code=401, detail="Invalid token")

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
        "type": txn_type,
        "amount": amount,
        "fee": fee,
        "points_earned": points_earned,
        "description": description,
        "reference": reference,
        "created_at": datetime.now(timezone.utc).isoformat()
    }
    await db.wallet_transactions.insert_one(txn)
    return txn

def calculate_fee(amount: float) -> float:
    """Calculate 4% platform fee"""
    return round(amount * (PLATFORM_FEE_PERCENT / 100), 2)

def calculate_points(amount: float) -> int:
    """Calculate 2% rewards points (2 points per K1)"""
    return int(amount * (REWARDS_PERCENT / 100))

# Routes
@router.get("")
async def get_my_wallet(current_user: dict = Depends(get_current_user)):
    """Get current user's wallet with balance and points"""
    wallet = await get_or_create_wallet(current_user["id"])
    return {
        **wallet,
        "fee_percent": PLATFORM_FEE_PERCENT,
        "rewards_percent": REWARDS_PERCENT
    }

@router.get("/balance")
async def get_wallet_balance(current_user: dict = Depends(get_current_user)):
    """Get wallet balance only"""
    wallet = await get_or_create_wallet(current_user["id"])
    return {
        "balance": wallet["balance"],
        "points": wallet["points"],
        "currency": wallet["currency"],
        "fee_percent": PLATFORM_FEE_PERCENT
    }

@router.post("/add-funds")
async def add_funds_to_wallet(
    request: AddFundsRequest,
    current_user: dict = Depends(get_current_user)
):
    """Initiate adding funds to wallet (creates pending transaction)"""
    if request.amount < 100:
        raise HTTPException(status_code=400, detail="Minimum amount is MWK 100")
    
    # Calculate 4% platform fee
    fee = calculate_fee(request.amount)
    total = request.amount + fee
    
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

@router.post("/add-funds/{txn_id}/complete")
async def complete_wallet_topup(
    txn_id: str,
    current_user: dict = Depends(get_current_user)
):
    """Complete wallet top-up after payment confirmation"""
    txn = await db.wallet_topups.find_one({
        "id": txn_id, 
        "user_id": current_user["id"],
        "status": "pending"
    }, {"_id": 0})
    
    if not txn:
        raise HTTPException(status_code=404, detail="Transaction not found or already completed")
    
    wallet = await get_or_create_wallet(current_user["id"])
    new_balance = wallet["balance"] + txn["amount"]
    
    # Calculate 2% rewards points
    points_earned = calculate_points(txn["amount"])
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
    
    await db.wallet_topups.update_one(
        {"id": txn_id},
        {"$set": {"status": "completed", "completed_at": datetime.now(timezone.utc).isoformat()}}
    )
    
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
    request: WalletPayRequest,
    current_user: dict = Depends(get_current_user)
):
    """Pay for utility directly from wallet balance"""
    wallet = await get_or_create_wallet(current_user["id"])
    
    # Calculate 4% platform fee (deducted from user's payment)
    fee = calculate_fee(request.amount)
    total = request.amount + fee
    
    if wallet["balance"] < total:
        raise HTTPException(
            status_code=400, 
            detail=f"Insufficient balance. Need MWK {total:,.0f} (includes {PLATFORM_FEE_PERCENT}% fee), have MWK {wallet['balance']:,.0f}"
        )
    
    new_balance = wallet["balance"] - total
    
    # Calculate 2% rewards points
    points_earned = calculate_points(request.amount)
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
    token = ''.join([str(random.randint(0, 9)) for _ in range(20)])
    
    txn_id = str(uuid.uuid4())
    reference = f"WP{datetime.now().strftime('%Y%m%d%H%M%S')}{txn_id[:8].upper()}"
    
    transaction = {
        "id": txn_id,
        "user_id": current_user["id"],
        "provider_code": request.provider_code,
        "account_number": request.account_number,
        "amount": request.amount,
        "fee": fee,
        "fee_percent": PLATFORM_FEE_PERCENT,
        "total": total,
        "status": "success",
        "token": token,
        "token_units": round(request.amount / 50, 2),
        "reference": reference,
        "payment_method": "wallet",
        "currency": "MWK",
        "created_at": datetime.now(timezone.utc).isoformat(),
        "completed_at": datetime.now(timezone.utc).isoformat()
    }
    await db.transactions.insert_one(transaction)
    
    await add_wallet_transaction(
        current_user["id"], "debit", total,
        f"Payment for {request.provider_code} - {request.account_number}",
        reference, fee, points_earned
    )
    
    # Create notification
    await db.notifications.insert_one({
        "id": str(uuid.uuid4()),
        "user_id": current_user["id"],
        "title": "Payment Successful",
        "message": f"Paid MWK {request.amount:,.0f} for {request.provider_code}. Token: {token}",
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
        "points_earned": points_earned,
        "reference": reference,
        "message": f"Payment successful! Token: {token}"
    }

@router.post("/transfer")
async def transfer_to_user(
    request: TransferRequest,
    current_user: dict = Depends(get_current_user)
):
    """Transfer funds to another user's wallet"""
    if request.amount < 100:
        raise HTTPException(status_code=400, detail="Minimum transfer is MWK 100")
    
    # Normalize phone number
    recipient_phone = request.recipient_phone.strip()
    if not recipient_phone.startswith("+"):
        recipient_phone = "+265" + recipient_phone.lstrip("0")
    
    recipient = await db.users.find_one({"phone": recipient_phone}, {"_id": 0})
    if not recipient:
        raise HTTPException(status_code=404, detail="Recipient not found. Make sure they have an account.")
    
    if recipient["id"] == current_user["id"]:
        raise HTTPException(status_code=400, detail="Cannot transfer to yourself")
    
    # Calculate 4% platform fee
    fee = calculate_fee(request.amount)
    total = request.amount + fee
    
    sender_wallet = await get_or_create_wallet(current_user["id"])
    if sender_wallet["balance"] < total:
        raise HTTPException(
            status_code=400, 
            detail=f"Insufficient balance. Need MWK {total:,.0f}, have MWK {sender_wallet['balance']:,.0f}"
        )
    
    # Deduct from sender
    await db.wallets.update_one(
        {"user_id": current_user["id"]},
        {"$inc": {"balance": -total}, "$set": {"updated_at": datetime.now(timezone.utc).isoformat()}}
    )
    
    # Add to recipient (they receive the full amount, no fee deducted)
    await get_or_create_wallet(recipient["id"])
    await db.wallets.update_one(
        {"user_id": recipient["id"]},
        {"$inc": {"balance": request.amount}, "$set": {"updated_at": datetime.now(timezone.utc).isoformat()}}
    )
    
    reference = f"TRF{datetime.now().strftime('%Y%m%d%H%M%S')}{str(uuid.uuid4())[:6].upper()}"
    
    await add_wallet_transaction(
        current_user["id"], "debit", total,
        f"Transfer to {recipient['full_name']} ({request.recipient_phone})" + (f": {request.note}" if request.note else ""),
        reference, fee, 0
    )
    
    await add_wallet_transaction(
        recipient["id"], "credit", request.amount,
        f"Transfer from {current_user['full_name']}",
        reference, 0, 0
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
        "new_balance": sender_wallet["balance"] - total,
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
