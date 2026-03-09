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
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())
    completed_at: Optional[str] = None

class TransactionCreate(BaseModel):
    provider_code: str
    account_number: str
    amount: float
    location: Optional[dict] = None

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
    
    transaction = Transaction(
        user_id=current_user["id"],
        provider_code=tx.provider_code,
        account_number=tx.account_number,
        amount=tx.amount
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
    
    paychangu_secret = os.environ.get('PAYCHANGU_SECRET')
    paychangu_base_url = os.environ.get('PAYCHANGU_BASE_URL', 'https://api.paychangu.com')
    webhook_url = os.environ.get('PUBLIC_WEBHOOK_URL')
    
    # For demo, simulate successful payment
    if not paychangu_secret:
        # Generate mock token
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
        async with httpx.AsyncClient() as http_client:
            response = await http_client.post(
                f"{paychangu_base_url}/payment",
                headers={
                    "Authorization": f"Bearer {paychangu_secret}",
                    "Content-Type": "application/json"
                },
                json={
                    "amount": tx["amount"],
                    "currency": tx["currency"],
                    "tx_ref": tx["reference"],
                    "callback_url": webhook_url,
                    "return_url": os.environ.get('FRONTEND_URL', 'http://localhost:3000') + "/payment/callback",
                    "customer": {
                        "phone_number": current_user["phone"]
                    },
                    "meta": {
                        "transaction_id": transaction_id,
                        "provider": tx["provider_code"],
                        "account_number": tx["account_number"]
                    }
                }
            )
            
            if response.status_code == 200:
                data = response.json()
                payment_url = data.get("data", {}).get("checkout_url")
                
                await db.transactions.update_one(
                    {"id": transaction_id},
                    {"$set": {"payment_url": payment_url}}
                )
                
                return {
                    "success": True,
                    "payment_url": payment_url,
                    "reference": tx["reference"]
                }
            else:
                raise HTTPException(status_code=500, detail="Payment initiation failed")
                
    except httpx.RequestError as e:
        logger.error(f"PayChangu request error: {e}")
        raise HTTPException(status_code=500, detail="Payment service unavailable")

@api_router.post("/webhook")
async def payment_webhook(payload: dict):
    """Handle payment webhook from PayChangu"""
    logger.info(f"Webhook received: {payload}")
    
    reference = payload.get("tx_ref") or payload.get("reference")
    status = payload.get("status", "").lower()
    
    if not reference:
        return {"received": True}
    
    # Log webhook
    await db.webhook_logs.insert_one({
        "id": str(uuid.uuid4()),
        "reference": reference,
        "payload": payload,
        "created_at": datetime.now(timezone.utc).isoformat()
    })
    
    # Map status
    status_map = {
        "successful": "success",
        "success": "success",
        "completed": "success",
        "failed": "failed",
        "cancelled": "failed"
    }
    
    new_status = status_map.get(status, "pending")
    
    # Update transaction
    tx = await db.transactions.find_one({"reference": reference}, {"_id": 0})
    if tx:
        update_data = {"status": new_status}
        
        if new_status == "success":
            # Generate token
            update_data["token"] = generate_token()
            update_data["token_units"] = round(tx["amount"] / 50, 2)
            update_data["completed_at"] = datetime.now(timezone.utc).isoformat()
        
        await db.transactions.update_one(
            {"reference": reference},
            {"$set": update_data}
        )
    
    return {"received": True, "status": new_status}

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
    
    return {
        "total_spent": total_spent,
        "total_tokens": total_tokens,
        "saved_accounts": accounts_count,
        "recent_transactions": recent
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
