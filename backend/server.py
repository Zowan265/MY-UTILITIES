from fastapi import FastAPI, APIRouter, HTTPException, Depends, BackgroundTasks
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from dotenv import load_dotenv
from starlette.middleware.cors import CORSMiddleware
from motor.motor_asyncio import AsyncIOMotorClient
import os
import logging
import random
import string
import httpx
from pathlib import Path
from pydantic import BaseModel, Field, ConfigDict, EmailStr
from typing import List, Optional
import uuid
from datetime import datetime, timezone, timedelta
from jose import jwt, JWTError
import hashlib

ROOT_DIR = Path(__file__).parent
load_dotenv(ROOT_DIR / '.env')

# MongoDB connection
mongo_url = os.environ['MONGO_URL']
client = AsyncIOMotorClient(mongo_url)
db = client[os.environ['DB_NAME']]

# JWT Config
JWT_SECRET = os.environ.get('JWT_SECRET', 'myutilities_secret_key_2024')
JWT_ALGORITHM = "HS256"
JWT_EXPIRATION_HOURS = 24 * 7  # 7 days

# PayChangu Config
PAYCHANGU_SECRET_KEY = os.environ.get('PAYCHANGU_SECRET_KEY')
PAYCHANGU_PUBLIC_KEY = os.environ.get('PAYCHANGU_PUBLIC_KEY')
PAYCHANGU_BASE_URL = os.environ.get('PAYCHANGU_BASE_URL', 'https://api.paychangu.com')

# Create the main app
app = FastAPI(title="My Utilities API", version="1.0.0")

# Create a router with the /api prefix
api_router = APIRouter(prefix="/api")

# Security
security = HTTPBearer(auto_error=False)

# Logging
logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(name)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)

# ============== MODELS ==============

class OTPRequest(BaseModel):
    phone: str

class OTPVerify(BaseModel):
    phone: str
    code: str

class UserCreate(BaseModel):
    phone: str
    full_name: str
    email: Optional[str] = None

class UserResponse(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str
    phone: str
    full_name: str
    email: Optional[str] = None
    created_at: str
    is_verified: bool = False

class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserResponse

class Provider(BaseModel):
    model_config = ConfigDict(extra="ignore")
    code: str
    name: str
    type: str  # electricity, water, tv
    is_active: bool = True
    locations: List[dict] = []
    packages: Optional[List[dict]] = None
    account_label: Optional[str] = None

class SavedAccount(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    user_id: str
    provider_code: str
    account_number: str
    nickname: str
    location: Optional[dict] = None
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

class SavedAccountCreate(BaseModel):
    provider_code: str
    account_number: str
    nickname: str
    location: Optional[dict] = None

class Transaction(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    user_id: str
    provider_code: str
    account_number: str
    amount: float
    currency: str = "MWK"
    status: str = "pending"  # pending, success, failed
    token: Optional[str] = None
    token_units: Optional[float] = None
    reference: str = Field(default_factory=lambda: ''.join(random.choices(string.ascii_uppercase + string.digits, k=12)))
    payment_url: Optional[str] = None
    package_name: Optional[str] = None  # For TV subscriptions
    expires_at: Optional[str] = None  # Subscription expiry date
    reminder_sent: bool = False  # Track if renewal reminder was sent
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())
    completed_at: Optional[str] = None

class TransactionCreate(BaseModel):
    provider_code: str
    account_number: str
    amount: float
    location: Optional[dict] = None
    package_name: Optional[str] = None  # For TV subscriptions

class ShareTokenRequest(BaseModel):
    transaction_id: str
    method: str  # sms, email
    recipient: str  # phone number or email

class LocationData(BaseModel):
    name: str
    code: str
    latitude: Optional[float] = None
    longitude: Optional[float] = None

# ============== HELPER FUNCTIONS ==============

def generate_otp() -> str:
    return ''.join(random.choices(string.digits, k=6))

def generate_token(token_length: int = 20) -> str:
    return ''.join(random.choices(string.digits, k=token_length))

def create_jwt_token(user_id: str, phone: str) -> str:
    expire = datetime.now(timezone.utc) + timedelta(hours=JWT_EXPIRATION_HOURS)
    payload = {
        "sub": user_id,
        "phone": phone,
        "exp": expire
    }
    return jwt.encode(payload, JWT_SECRET, algorithm=JWT_ALGORITHM)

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

# ============== SEED DATA ==============

async def seed_providers():
    existing = await db.providers.count_documents({})
    if existing == 0:
        providers = [
            {
                "code": "ESCOM",
                "name": "ESCOM (Electricity Supply Corporation of Malawi)",
                "type": "electricity",
                "is_active": True,
                "locations": [
                    {"name": "Blantyre", "code": "BT", "latitude": -15.7861, "longitude": 35.0058},
                    {"name": "Lilongwe", "code": "LL", "latitude": -13.9626, "longitude": 33.7741},
                    {"name": "Mzuzu", "code": "MZ", "latitude": -11.4658, "longitude": 34.0207},
                    {"name": "Zomba", "code": "ZB", "latitude": -15.3833, "longitude": 35.3167},
                    {"name": "Mangochi", "code": "MG", "latitude": -14.4833, "longitude": 35.2500},
                ]
            },
            {
                "code": "LWB",
                "name": "Lilongwe Water Board",
                "type": "water",
                "is_active": True,
                "locations": [
                    {"name": "Lilongwe City", "code": "LLC", "latitude": -13.9626, "longitude": 33.7741},
                    {"name": "Area 1-10", "code": "A1-10", "latitude": -13.9700, "longitude": 33.7800},
                    {"name": "Area 11-25", "code": "A11-25", "latitude": -13.9550, "longitude": 33.7650},
                    {"name": "Area 43-50", "code": "A43-50", "latitude": -13.9450, "longitude": 33.7550},
                ]
            },
            {
                "code": "BWB",
                "name": "Blantyre Water Board",
                "type": "water",
                "is_active": True,
                "locations": [
                    {"name": "Blantyre City", "code": "BLC", "latitude": -15.7861, "longitude": 35.0058},
                    {"name": "Limbe", "code": "LMB", "latitude": -15.8167, "longitude": 35.0500},
                    {"name": "Ndirande", "code": "NDR", "latitude": -15.7700, "longitude": 35.0400},
                    {"name": "Chilomoni", "code": "CHI", "latitude": -15.8000, "longitude": 35.0300},
                ]
            },
            {
                "code": "NRWB",
                "name": "Northern Region Water Board",
                "type": "water",
                "is_active": True,
                "locations": [
                    {"name": "Mzuzu City", "code": "MZC", "latitude": -11.4658, "longitude": 34.0207},
                    {"name": "Karonga", "code": "KRG", "latitude": -9.9333, "longitude": 33.9333},
                    {"name": "Chitipa", "code": "CTP", "latitude": -9.7000, "longitude": 33.2667},
                ]
            },
            {
                "code": "DSTV",
                "name": "DStv (MultiChoice Malawi)",
                "type": "tv",
                "is_active": True,
                "account_label": "Smart Card Number",
                "packages": [
                    {"name": "DStv Premium", "code": "PREMIUM", "price": 89000},
                    {"name": "DStv Compact Plus", "code": "COMPACT_PLUS", "price": 55000},
                    {"name": "DStv Compact", "code": "COMPACT", "price": 35000},
                    {"name": "DStv Family", "code": "FAMILY", "price": 19000},
                    {"name": "DStv Access", "code": "ACCESS", "price": 9500},
                    {"name": "DStv Lite", "code": "LITE", "price": 5500},
                ],
                "locations": []
            },
            {
                "code": "GOTV",
                "name": "GOtv (MultiChoice Malawi)",
                "type": "tv",
                "is_active": True,
                "account_label": "IUC Number",
                "packages": [
                    {"name": "GOtv Supa", "code": "SUPA", "price": 15000},
                    {"name": "GOtv Max", "code": "MAX", "price": 9500},
                    {"name": "GOtv Plus", "code": "PLUS", "price": 6500},
                    {"name": "GOtv Value", "code": "VALUE", "price": 4500},
                    {"name": "GOtv Lite", "code": "LITE", "price": 2500},
                ],
                "locations": []
            }
        ]
        await db.providers.insert_many(providers)
        logger.info("Seeded providers data")

# ============== AUTH ENDPOINTS ==============

@api_router.post("/auth/send-otp")
async def send_otp(request: OTPRequest):
    """Send OTP to phone number"""
    phone = request.phone.strip()
    if not phone.startswith("+"):
        phone = "+265" + phone.lstrip("0")  # Default to Malawi country code
    
    otp_code = generate_otp()
    expires_at = datetime.now(timezone.utc) + timedelta(minutes=10)
    
    # Store OTP in database
    await db.otp_codes.update_one(
        {"phone": phone},
        {"$set": {
            "phone": phone,
            "code": otp_code,
            "expires_at": expires_at.isoformat(),
            "verified": False,
            "created_at": datetime.now(timezone.utc).isoformat()
        }},
        upsert=True
    )
    
    # Try to send via Twilio if configured
    twilio_sid = os.environ.get('TWILIO_ACCOUNT_SID')
    twilio_token = os.environ.get('TWILIO_AUTH_TOKEN')
    twilio_verify_sid = os.environ.get('TWILIO_VERIFY_SERVICE')
    
    sms_sent = False
    if twilio_sid and twilio_token and twilio_verify_sid:
        try:
            from twilio.rest import Client
            twilio_client = Client(twilio_sid, twilio_token)
            verification = twilio_client.verify.services(twilio_verify_sid).verifications.create(
                to=phone, channel="sms"
            )
            sms_sent = True
            logger.info(f"OTP sent via Twilio to {phone}")
        except Exception as e:
            logger.warning(f"Twilio SMS failed: {e}")
    
    # For development, log the OTP
    if not sms_sent:
        logger.info(f"[DEV] OTP for {phone}: {otp_code}")
    
    return {
        "success": True,
        "message": "OTP sent successfully",
        "phone": phone,
        "dev_otp": otp_code if not sms_sent else None  # Only show in dev mode
    }

@api_router.post("/auth/verify-otp", response_model=TokenResponse)
async def verify_otp(request: OTPVerify):
    """Verify OTP and return JWT token"""
    phone = request.phone.strip()
    if not phone.startswith("+"):
        phone = "+265" + phone.lstrip("0")
    
    # Check OTP in database
    otp_record = await db.otp_codes.find_one({"phone": phone}, {"_id": 0})
    
    if not otp_record:
        raise HTTPException(status_code=400, detail="No OTP found for this number. Please request a new OTP.")
    
    expires_at = datetime.fromisoformat(otp_record["expires_at"])
    if datetime.now(timezone.utc) > expires_at:
        raise HTTPException(status_code=400, detail="OTP has expired. Please request a new one.")
    
    if otp_record["code"] != request.code:
        raise HTTPException(status_code=400, detail="Invalid OTP code")
    
    # Mark OTP as verified
    await db.otp_codes.update_one({"phone": phone}, {"$set": {"verified": True}})
    
    # Find or create user
    user = await db.users.find_one({"phone": phone}, {"_id": 0})
    
    if not user:
        # Create new user
        user = {
            "id": str(uuid.uuid4()),
            "phone": phone,
            "full_name": "",
            "email": None,
            "created_at": datetime.now(timezone.utc).isoformat(),
            "is_verified": True
        }
        await db.users.insert_one(user)
    else:
        # Update verification status
        await db.users.update_one({"phone": phone}, {"$set": {"is_verified": True}})
        user["is_verified"] = True
    
    # Generate JWT
    token = create_jwt_token(user["id"], phone)
    
    return TokenResponse(
        access_token=token,
        user=UserResponse(**user)
    )

@api_router.put("/auth/profile")
async def update_profile(
    full_name: str = None,
    email: str = None,
    current_user: dict = Depends(get_current_user)
):
    """Update user profile"""
    update_data = {}
    if full_name:
        update_data["full_name"] = full_name
    if email:
        update_data["email"] = email
    
    if update_data:
        await db.users.update_one({"id": current_user["id"]}, {"$set": update_data})
    
    updated_user = await db.users.find_one({"id": current_user["id"]}, {"_id": 0})
    return UserResponse(**updated_user)

@api_router.get("/auth/me", response_model=UserResponse)
async def get_me(current_user: dict = Depends(get_current_user)):
    """Get current user"""
    return UserResponse(**current_user)

# ============== PROVIDER ENDPOINTS ==============

@api_router.get("/providers", response_model=List[Provider])
async def get_providers():
    """Get all active utility providers"""
    providers = await db.providers.find({"is_active": True}, {"_id": 0}).to_list(100)
    return providers

@api_router.get("/providers/{code}", response_model=Provider)
async def get_provider(code: str):
    """Get provider by code"""
    provider = await db.providers.find_one({"code": code}, {"_id": 0})
    if not provider:
        raise HTTPException(status_code=404, detail="Provider not found")
    return Provider(**provider)

# ============== SAVED ACCOUNTS ENDPOINTS ==============

@api_router.post("/accounts", response_model=SavedAccount)
async def create_saved_account(
    account: SavedAccountCreate,
    current_user: dict = Depends(get_current_user)
):
    """Save a meter/account number"""
    saved_account = SavedAccount(
        user_id=current_user["id"],
        **account.model_dump()
    )
    await db.saved_accounts.insert_one(saved_account.model_dump())
    return saved_account

@api_router.get("/accounts", response_model=List[SavedAccount])
async def get_saved_accounts(current_user: dict = Depends(get_current_user)):
    """Get all saved accounts for current user"""
    accounts = await db.saved_accounts.find(
        {"user_id": current_user["id"]}, 
        {"_id": 0}
    ).to_list(100)
    return accounts

@api_router.delete("/accounts/{account_id}")
async def delete_saved_account(
    account_id: str,
    current_user: dict = Depends(get_current_user)
):
    """Delete a saved account"""
    result = await db.saved_accounts.delete_one({
        "id": account_id,
        "user_id": current_user["id"]
    })
    if result.deleted_count == 0:
        raise HTTPException(status_code=404, detail="Account not found")
    return {"success": True}

# ============== TRANSACTION ENDPOINTS ==============

@api_router.post("/transactions", response_model=Transaction)
async def create_transaction(
    tx: TransactionCreate,
    current_user: dict = Depends(get_current_user)
):
    """Create a new transaction (buy tokens)"""
    # Verify provider exists
    provider = await db.providers.find_one({"code": tx.provider_code}, {"_id": 0})
    if not provider:
        raise HTTPException(status_code=400, detail="Invalid provider")
    
    # Calculate expiry for TV subscriptions (30 days)
    expires_at = None
    if provider.get("type") == "tv":
        expires_at = (datetime.now(timezone.utc) + timedelta(days=30)).isoformat()
    
    transaction = Transaction(
        user_id=current_user["id"],
        provider_code=tx.provider_code,
        account_number=tx.account_number,
        amount=tx.amount,
        package_name=tx.package_name,
        expires_at=expires_at
    )
    
    await db.transactions.insert_one(transaction.model_dump())
    return transaction

@api_router.get("/transactions", response_model=List[Transaction])
async def get_transactions(
    limit: int = 50,
    current_user: dict = Depends(get_current_user)
):
    """Get transaction history"""
    transactions = await db.transactions.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("created_at", -1).to_list(limit)
    return transactions

@api_router.get("/transactions/{tx_id}", response_model=Transaction)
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
    return Transaction(**tx)

# ============== PAYMENT ENDPOINTS ==============

@api_router.post("/payments/initiate")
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
    
    # Get provider info for description
    provider = await db.providers.find_one({"code": tx["provider_code"]}, {"_id": 0})
    provider_name = provider["name"] if provider else tx["provider_code"]
    
    # Prepare description
    description = f"{provider_name} - {tx['account_number']}"
    if tx.get("package_name"):
        description = f"{tx['package_name']} - {tx['account_number']}"
    
    # Check if PayChangu is configured
    if not PAYCHANGU_SECRET_KEY:
        # Demo mode - generate mock token
        logger.info("PayChangu not configured - using demo mode")
        token = generate_token()
        token_units = tx["amount"] / 50  # Assuming 50 MWK per unit
        
        await db.transactions.update_one(
            {"id": transaction_id},
            {"$set": {
                "status": "success",
                "token": token,
                "token_units": round(token_units, 2),
                "completed_at": datetime.now(timezone.utc).isoformat()
            }}
        )
        
        updated_tx = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
        return {
            "success": True,
            "message": "Payment processed successfully (Demo Mode)",
            "transaction": Transaction(**updated_tx),
            "demo_mode": True
        }
    
    # Real PayChangu integration
    try:
        # Get frontend URL for callback
        frontend_url = os.environ.get('FRONTEND_URL', 'https://smartpay-utility.preview.emergentagent.com')
        webhook_url = os.environ.get('REACT_APP_BACKEND_URL', 'https://smartpay-utility.preview.emergentagent.com')
        
        payload = {
            "amount": str(int(tx["amount"])),  # PayChangu expects string
            "currency": "MWK",
            "email": current_user.get("email") or f"{current_user['phone'].replace('+', '')}@myutilities.mw",
            "first_name": current_user.get("full_name", "Customer").split()[0] if current_user.get("full_name") else "Customer",
            "last_name": current_user.get("full_name", "User").split()[-1] if current_user.get("full_name") else "User",
            "callback_url": f"{webhook_url}/api/webhook/paychangu",
            "return_url": f"{webhook_url}/api/payment/return?transaction_id={transaction_id}",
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
            
            logger.info(f"PayChangu response status: {response.status_code}")
            logger.info(f"PayChangu response: {response.text[:500]}")
            
            if response.status_code in [200, 201]:
                data = response.json()
                
                # PayChangu returns checkout_url or link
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
                    logger.error(f"No payment URL in response: {data}")
                    raise HTTPException(status_code=500, detail="No payment URL received")
            else:
                logger.error(f"PayChangu API error: {response.status_code} - {response.text}")
                raise HTTPException(status_code=response.status_code, detail=f"Payment initiation failed: {response.text}")
                
    except httpx.TimeoutException:
        logger.error("PayChangu request timeout")
        raise HTTPException(status_code=504, detail="Payment service timeout. Please try again.")
    except httpx.RequestError as e:
        logger.error(f"PayChangu request error: {e}")
        raise HTTPException(status_code=500, detail="Payment service unavailable")

@api_router.post("/webhook")
async def payment_webhook(payload: dict):
    """Handle payment webhook from PayChangu (legacy)"""
    return await handle_paychangu_webhook(payload)

@api_router.post("/webhook/paychangu")
async def handle_paychangu_webhook(payload: dict):
    """Handle payment webhook from PayChangu"""
    logger.info(f"PayChangu webhook received: {payload}")
    
    # Extract data - PayChangu sends different formats
    data = payload.get("data", payload)
    reference = data.get("tx_ref") or data.get("reference") or payload.get("tx_ref")
    status = (data.get("status") or payload.get("status", "")).lower()
    
    if not reference:
        logger.warning("Webhook missing reference")
        return {"received": True}
    
    # Log webhook
    await db.webhook_logs.insert_one({
        "id": str(uuid.uuid4()),
        "reference": reference,
        "payload": payload,
        "created_at": datetime.now(timezone.utc).isoformat()
    })
    
    # Map PayChangu status to our status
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
    logger.info(f"Processing webhook: ref={reference}, status={status} -> {new_status}")
    
    # Find and update transaction
    tx = await db.transactions.find_one({"reference": reference}, {"_id": 0})
    if tx:
        update_data = {"status": new_status}
        
        if new_status == "success":
            # Generate token for successful payment
            update_data["token"] = generate_token()
            update_data["token_units"] = round(tx["amount"] / 50, 2)
            update_data["completed_at"] = datetime.now(timezone.utc).isoformat()
            
            # Set expiry for TV subscriptions (30 days from now)
            provider = await db.providers.find_one({"code": tx["provider_code"]}, {"_id": 0})
            if provider and provider.get("type") == "tv":
                update_data["expires_at"] = (datetime.now(timezone.utc) + timedelta(days=30)).isoformat()
            
            logger.info(f"Payment successful: ref={reference}, token={update_data['token']}")
        
        await db.transactions.update_one(
            {"reference": reference},
            {"$set": update_data}
        )
    else:
        logger.warning(f"Transaction not found for reference: {reference}")
    
    return {"received": True, "status": new_status}

# Public endpoint for checking transaction status (no auth required for callback)
@api_router.get("/transactions/status/{tx_id}")
async def get_transaction_status_public(tx_id: str):
    """Get transaction status without authentication (for payment callbacks)"""
    tx = await db.transactions.find_one({"id": tx_id}, {"_id": 0})
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")
    
    return {
        "id": tx["id"],
        "status": tx["status"],
        "token": tx.get("token"),
        "token_units": tx.get("token_units"),
        "provider_code": tx["provider_code"],
        "account_number": tx["account_number"],
        "amount": tx["amount"],
        "reference": tx["reference"],
        "completed_at": tx.get("completed_at")
    }

# Handle PayChangu return redirect (can be GET or POST)
@api_router.get("/payment/return")
async def payment_return_get(
    tx_ref: Optional[str] = None,
    status: Optional[str] = None,
    transaction_id: Optional[str] = None
):
    """Handle GET redirect from PayChangu after payment"""
    logger.info(f"Payment return GET: tx_ref={tx_ref}, status={status}, transaction_id={transaction_id}")
    
    # Find transaction by reference or ID
    tx = None
    if tx_ref:
        tx = await db.transactions.find_one({"reference": tx_ref}, {"_id": 0})
    elif transaction_id:
        tx = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
    
    if tx and status:
        status_lower = status.lower()
        if status_lower in ["successful", "success", "completed"]:
            # Update transaction if not already updated by webhook
            if tx["status"] == "pending":
                update_data = {
                    "status": "success",
                    "token": generate_token(),
                    "token_units": round(tx["amount"] / 50, 2),
                    "completed_at": datetime.now(timezone.utc).isoformat()
                }
                await db.transactions.update_one({"id": tx["id"]}, {"$set": update_data})
    
    # Redirect to frontend
    frontend_url = os.environ.get('FRONTEND_URL', 'https://smartpay-utility.preview.emergentagent.com')
    tx_id = tx["id"] if tx else (transaction_id or "")
    redirect_url = f"{frontend_url}/payment/callback?tx={tx_id}&status={status or 'unknown'}"
    
    from fastapi.responses import RedirectResponse
    return RedirectResponse(url=redirect_url, status_code=302)

@api_router.post("/payment/return")
async def payment_return_post(
    payload: dict = None,
    tx_ref: Optional[str] = None,
    status: Optional[str] = None
):
    """Handle POST redirect from PayChangu after payment"""
    logger.info(f"Payment return POST: payload={payload}, tx_ref={tx_ref}, status={status}")
    
    # Extract from payload if provided
    if payload:
        tx_ref = payload.get("tx_ref") or payload.get("data", {}).get("tx_ref") or tx_ref
        status = payload.get("status") or payload.get("data", {}).get("status") or status
    
    # Find transaction
    tx = None
    if tx_ref:
        tx = await db.transactions.find_one({"reference": tx_ref}, {"_id": 0})
    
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
    
    # Redirect to frontend
    frontend_url = os.environ.get('FRONTEND_URL', 'https://smartpay-utility.preview.emergentagent.com')
    tx_id = tx["id"] if tx else ""
    redirect_url = f"{frontend_url}/payment/callback?tx={tx_id}&status={status or 'unknown'}"
    
    from fastapi.responses import RedirectResponse
    return RedirectResponse(url=redirect_url, status_code=302)

# ============== TOKEN SHARING ENDPOINTS ==============

@api_router.post("/share-token")
async def share_token(
    request: ShareTokenRequest,
    background_tasks: BackgroundTasks,
    current_user: dict = Depends(get_current_user)
):
    """Share token via SMS or Email"""
    tx = await db.transactions.find_one(
        {"id": request.transaction_id, "user_id": current_user["id"]},
        {"_id": 0}
    )
    
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")
    
    if not tx.get("token"):
        raise HTTPException(status_code=400, detail="No token available for this transaction")
    
    provider = await db.providers.find_one({"code": tx["provider_code"]}, {"_id": 0})
    provider_name = provider["name"] if provider else tx["provider_code"]
    
    message = f"""
My Utilities Token

Provider: {provider_name}
Meter: {tx['account_number']}
Token: {tx['token']}
Units: {tx.get('token_units', 'N/A')}
Amount: MWK {tx['amount']:,.2f}
Date: {tx['created_at'][:10]}

Shared by: {current_user.get('full_name') or current_user['phone']}
"""
    
    if request.method == "sms":
        # Try Twilio SMS
        twilio_sid = os.environ.get('TWILIO_ACCOUNT_SID')
        twilio_token = os.environ.get('TWILIO_AUTH_TOKEN')
        twilio_phone = os.environ.get('TWILIO_PHONE_NUMBER')
        
        if twilio_sid and twilio_token and twilio_phone:
            try:
                from twilio.rest import Client
                twilio_client = Client(twilio_sid, twilio_token)
                
                recipient = request.recipient
                if not recipient.startswith("+"):
                    recipient = "+265" + recipient.lstrip("0")
                
                twilio_client.messages.create(
                    body=message.strip(),
                    from_=twilio_phone,
                    to=recipient
                )
                return {"success": True, "message": "Token shared via SMS"}
            except Exception as e:
                logger.error(f"SMS send error: {e}")
                raise HTTPException(status_code=500, detail="Failed to send SMS")
        else:
            # Demo mode
            logger.info(f"[DEV] Would send SMS to {request.recipient}: {message}")
            return {"success": True, "message": "Token shared via SMS (Demo Mode)", "demo_mode": True}
    
    elif request.method == "email":
        sendgrid_key = os.environ.get('SENDGRID_API_KEY')
        sender_email = os.environ.get('SENDER_EMAIL', 'noreply@myutilities.mw')
        
        if sendgrid_key:
            try:
                from sendgrid import SendGridAPIClient
                from sendgrid.helpers.mail import Mail
                
                html_content = f"""
                <html>
                <body style="font-family: Arial, sans-serif; background-color: #1a1a1a; color: #ffffff; padding: 20px;">
                    <div style="max-width: 500px; margin: 0 auto; background: #2d2d2d; border-radius: 10px; padding: 30px;">
                        <h2 style="color: #7c3aed; margin-bottom: 20px;">My Utilities Token</h2>
                        <div style="background: #3d3d3d; border-radius: 8px; padding: 20px; margin: 15px 0;">
                            <p><strong>Provider:</strong> {provider_name}</p>
                            <p><strong>Meter Number:</strong> {tx['account_number']}</p>
                            <p style="font-size: 24px; color: #10b981; font-family: monospace; letter-spacing: 2px;"><strong>Token:</strong> {tx['token']}</p>
                            <p><strong>Units:</strong> {tx.get('token_units', 'N/A')}</p>
                            <p><strong>Amount:</strong> MWK {tx['amount']:,.2f}</p>
                        </div>
                        <p style="color: #888; font-size: 12px;">Shared by {current_user.get('full_name') or current_user['phone']}</p>
                    </div>
                </body>
                </html>
                """
                
                sg = SendGridAPIClient(sendgrid_key)
                mail = Mail(
                    from_email=sender_email,
                    to_emails=request.recipient,
                    subject=f"Your {provider_name} Token",
                    html_content=html_content
                )
                sg.send(mail)
                return {"success": True, "message": "Token shared via Email"}
            except Exception as e:
                logger.error(f"Email send error: {e}")
                raise HTTPException(status_code=500, detail="Failed to send Email")
        else:
            # Demo mode
            logger.info(f"[DEV] Would send email to {request.recipient}")
            return {"success": True, "message": "Token shared via Email (Demo Mode)", "demo_mode": True}
    
    raise HTTPException(status_code=400, detail="Invalid sharing method")

# ============== SUBSCRIPTION REMINDERS ==============

class ReminderSettings(BaseModel):
    model_config = ConfigDict(extra="ignore")
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    user_id: str
    provider_code: str
    account_number: str
    reminder_days: int = 3  # Days before expiry to send reminder
    reminder_enabled: bool = True
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())

class ReminderSettingsCreate(BaseModel):
    provider_code: str
    account_number: str
    reminder_days: int = 3
    reminder_enabled: bool = True

@api_router.post("/reminders", response_model=ReminderSettings)
async def create_reminder(
    reminder: ReminderSettingsCreate,
    current_user: dict = Depends(get_current_user)
):
    """Create subscription renewal reminder"""
    # Check if reminder already exists
    existing = await db.reminders.find_one({
        "user_id": current_user["id"],
        "provider_code": reminder.provider_code,
        "account_number": reminder.account_number
    }, {"_id": 0})
    
    if existing:
        # Update existing
        await db.reminders.update_one(
            {"id": existing["id"]},
            {"$set": {
                "reminder_days": reminder.reminder_days,
                "reminder_enabled": reminder.reminder_enabled
            }}
        )
        updated = await db.reminders.find_one({"id": existing["id"]}, {"_id": 0})
        return ReminderSettings(**updated)
    
    # Create new
    new_reminder = ReminderSettings(
        user_id=current_user["id"],
        **reminder.model_dump()
    )
    await db.reminders.insert_one(new_reminder.model_dump())
    return new_reminder

@api_router.get("/reminders", response_model=List[ReminderSettings])
async def get_reminders(current_user: dict = Depends(get_current_user)):
    """Get all reminder settings for user"""
    reminders = await db.reminders.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).to_list(100)
    return reminders

@api_router.delete("/reminders/{reminder_id}")
async def delete_reminder(
    reminder_id: str,
    current_user: dict = Depends(get_current_user)
):
    """Delete a reminder"""
    result = await db.reminders.delete_one({
        "id": reminder_id,
        "user_id": current_user["id"]
    })
    if result.deleted_count == 0:
        raise HTTPException(status_code=404, detail="Reminder not found")
    return {"success": True}

@api_router.get("/subscriptions/expiring")
async def get_expiring_subscriptions(
    days: int = 7,
    current_user: dict = Depends(get_current_user)
):
    """Get subscriptions expiring within specified days"""
    now = datetime.now(timezone.utc)
    future_date = now + timedelta(days=days)
    
    # Get TV transactions that are expiring soon
    expiring = await db.transactions.find({
        "user_id": current_user["id"],
        "status": "success",
        "expires_at": {"$ne": None},
        "provider_code": {"$in": ["DSTV", "GOTV"]}
    }, {"_id": 0}).to_list(100)
    
    # Filter by expiry date
    expiring_soon = []
    for tx in expiring:
        if tx.get("expires_at"):
            try:
                expiry = datetime.fromisoformat(tx["expires_at"].replace("Z", "+00:00"))
                if now <= expiry <= future_date:
                    days_left = (expiry - now).days
                    tx["days_until_expiry"] = days_left
                    expiring_soon.append(tx)
            except:
                pass
    
    # Sort by days until expiry
    expiring_soon.sort(key=lambda x: x.get("days_until_expiry", 999))
    
    return {
        "expiring_subscriptions": expiring_soon,
        "total": len(expiring_soon)
    }

@api_router.post("/reminders/check")
async def check_and_send_reminders():
    """Check for expiring subscriptions and mark reminders (internal/cron endpoint)"""
    now = datetime.now(timezone.utc)
    reminder_window = now + timedelta(days=7)
    
    # Get all active reminders
    reminders = await db.reminders.find({"reminder_enabled": True}, {"_id": 0}).to_list(1000)
    
    reminders_sent = []
    
    for reminder in reminders:
        # Find latest successful transaction for this account
        latest_tx = await db.transactions.find_one({
            "user_id": reminder["user_id"],
            "provider_code": reminder["provider_code"],
            "account_number": reminder["account_number"],
            "status": "success",
            "expires_at": {"$ne": None}
        }, {"_id": 0}, sort=[("created_at", -1)])
        
        if latest_tx and latest_tx.get("expires_at"):
            try:
                expiry = datetime.fromisoformat(latest_tx["expires_at"].replace("Z", "+00:00"))
                days_left = (expiry - now).days
                
                # Check if within reminder window and not already sent
                if 0 <= days_left <= reminder["reminder_days"] and not latest_tx.get("reminder_sent"):
                    # Mark reminder as sent
                    await db.transactions.update_one(
                        {"id": latest_tx["id"]},
                        {"$set": {"reminder_sent": True}}
                    )
                    
                    reminders_sent.append({
                        "user_id": reminder["user_id"],
                        "provider_code": reminder["provider_code"],
                        "account_number": reminder["account_number"],
                        "days_left": days_left,
                        "expires_at": latest_tx["expires_at"]
                    })
                    
                    logger.info(f"Reminder flagged: {reminder['provider_code']} - {reminder['account_number']} expires in {days_left} days")
            except Exception as e:
                logger.error(f"Error processing reminder: {e}")
    
    return {
        "checked": len(reminders),
        "reminders_sent": len(reminders_sent),
        "details": reminders_sent
    }

# ============== DASHBOARD ENDPOINTS ==============

@api_router.get("/dashboard/stats")
async def get_dashboard_stats(current_user: dict = Depends(get_current_user)):
    """Get dashboard statistics"""
    # Get total spent
    pipeline = [
        {"$match": {"user_id": current_user["id"], "status": "success"}},
        {"$group": {"_id": None, "total": {"$sum": "$amount"}, "count": {"$sum": 1}}}
    ]
    
    result = await db.transactions.aggregate(pipeline).to_list(1)
    total_spent = result[0]["total"] if result else 0
    total_tokens = result[0]["count"] if result else 0
    
    # Get recent transactions
    recent = await db.transactions.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("created_at", -1).limit(5).to_list(5)
    
    # Get saved accounts count
    accounts_count = await db.saved_accounts.count_documents({"user_id": current_user["id"]})
    
    # Get expiring subscriptions (within 7 days)
    now = datetime.now(timezone.utc)
    future_date = now + timedelta(days=7)
    
    expiring_txs = await db.transactions.find({
        "user_id": current_user["id"],
        "status": "success",
        "expires_at": {"$ne": None},
        "provider_code": {"$in": ["DSTV", "GOTV"]}
    }, {"_id": 0}).to_list(100)
    
    expiring_soon = []
    for tx in expiring_txs:
        if tx.get("expires_at"):
            try:
                expiry = datetime.fromisoformat(tx["expires_at"].replace("Z", "+00:00"))
                if now <= expiry <= future_date:
                    days_left = (expiry - now).days
                    expiring_soon.append({
                        "id": tx["id"],
                        "provider_code": tx["provider_code"],
                        "account_number": tx["account_number"],
                        "package_name": tx.get("package_name"),
                        "expires_at": tx["expires_at"],
                        "days_left": days_left
                    })
            except:
                pass
    
    return {
        "total_spent": total_spent,
        "total_tokens": total_tokens,
        "saved_accounts": accounts_count,
        "recent_transactions": recent,
        "expiring_subscriptions": expiring_soon
    }

# ============== HEALTH & INIT ==============

@api_router.get("/")
async def root():
    return {"message": "My Utilities API", "version": "1.0.0"}

@api_router.get("/health")
async def health_check():
    return {"status": "healthy", "timestamp": datetime.now(timezone.utc).isoformat()}

# Include the router
app.include_router(api_router)

# CORS
app.add_middleware(
    CORSMiddleware,
    allow_credentials=True,
    allow_origins=os.environ.get('CORS_ORIGINS', '*').split(','),
    allow_methods=["*"],
    allow_headers=["*"],
)

@app.on_event("startup")
async def startup_event():
    await seed_providers()
    logger.info("Application started - Providers seeded")

@app.on_event("shutdown")
async def shutdown_db_client():
    client.close()
