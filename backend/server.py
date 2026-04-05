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
from pydantic import BaseModel, Field, ConfigDict
from typing import List, Optional
import uuid
from datetime import datetime, timezone, timedelta
from jose import jwt, JWTError

ROOT_DIR = Path(__file__).parent
load_dotenv(ROOT_DIR / '.env')

# MongoDB connection
mongo_url = os.environ.get('MONGO_URL', 'mongodb://localhost:27017')
client = AsyncIOMotorClient(mongo_url)
db = client[os.environ.get('DB_NAME', 'test_database')]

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
    is_admin: bool = False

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
    package_name: Optional[str] = None
    expires_at: Optional[str] = None
    reminder_sent: bool = False
    created_at: str = Field(default_factory=lambda: datetime.now(timezone.utc).isoformat())
    completed_at: Optional[str] = None

class TransactionCreate(BaseModel):
    provider_code: str
    account_number: str
    amount: float
    location: Optional[dict] = None
    package_name: Optional[str] = None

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

def create_jwt_token(user_id: str, phone: str, is_admin: bool = False) -> str:
    expire = datetime.now(timezone.utc) + timedelta(hours=JWT_EXPIRATION_HOURS)
    payload = {
        "sub": user_id,
        "phone": phone,
        "is_admin": is_admin,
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

async def get_admin_user(current_user: dict = Depends(get_current_user)):
    if not current_user.get("is_admin"):
        raise HTTPException(status_code=403, detail="Admin access required")
    return current_user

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

async def seed_admin_user():
    """Seed the admin user - Bilal Luwemba"""
    admin_phone = "+265984664723"
    existing = await db.users.find_one({"phone": admin_phone})
    if not existing:
        admin_user = {
            "id": str(uuid.uuid4()),
            "phone": admin_phone,
            "full_name": "Bilal Luwemba",
            "email": "admin@myutilities.mw",
            "created_at": datetime.now(timezone.utc).isoformat(),
            "is_verified": True,
            "is_admin": True
        }
        await db.users.insert_one(admin_user)
        logger.info(f"Admin user created: Bilal Luwemba ({admin_phone})")
    else:
        # Ensure admin flag is set
        await db.users.update_one({"phone": admin_phone}, {"$set": {"is_admin": True, "full_name": "Bilal Luwemba"}})
        logger.info("Admin user already exists, updated admin flag")

# ============== AUTH ENDPOINTS ==============

@api_router.post("/auth/send-otp")
async def send_otp(request: OTPRequest):
    """Send OTP to phone number"""
    phone = request.phone.strip()
    if not phone.startswith("+"):
        phone = "+265" + phone.lstrip("0")
    
    otp_code = generate_otp()
    expires_at = datetime.now(timezone.utc) + timedelta(minutes=10)
    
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
    
    # Log OTP for demo/testing
    logger.info(f"OTP for {phone}: {otp_code}")
    
    return {
        "success": True,
        "message": "OTP sent successfully",
        "phone": phone,
        "dev_otp": otp_code  # Show OTP for demo mode
    }

@api_router.post("/auth/verify-otp", response_model=TokenResponse)
async def verify_otp(request: OTPVerify):
    """Verify OTP and return JWT token"""
    phone = request.phone.strip()
    if not phone.startswith("+"):
        phone = "+265" + phone.lstrip("0")
    
    otp_record = await db.otp_codes.find_one({"phone": phone}, {"_id": 0})
    
    if not otp_record:
        raise HTTPException(status_code=400, detail="No OTP found. Please request a new OTP.")
    
    expires_at = datetime.fromisoformat(otp_record["expires_at"])
    if datetime.now(timezone.utc) > expires_at:
        raise HTTPException(status_code=400, detail="OTP expired. Please request a new one.")
    
    if otp_record["code"] != request.code:
        raise HTTPException(status_code=400, detail="Invalid OTP code")
    
    await db.otp_codes.update_one({"phone": phone}, {"$set": {"verified": True}})
    
    user = await db.users.find_one({"phone": phone}, {"_id": 0})
    
    if not user:
        user = {
            "id": str(uuid.uuid4()),
            "phone": phone,
            "full_name": "",
            "email": None,
            "created_at": datetime.now(timezone.utc).isoformat(),
            "is_verified": True,
            "is_admin": False
        }
        await db.users.insert_one(user)
    else:
        await db.users.update_one({"phone": phone}, {"$set": {"is_verified": True}})
        user["is_verified"] = True
    
    token = create_jwt_token(user["id"], phone, user.get("is_admin", False))
    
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

# ============== ADMIN ENDPOINTS ==============

@api_router.get("/admin/analytics")
async def get_admin_analytics(admin_user: dict = Depends(get_admin_user)):
    """Get admin analytics dashboard data"""
    
    # Total users
    total_users = await db.users.count_documents({})
    admin_users = await db.users.count_documents({"is_admin": True})
    
    # Users by date (last 30 days)
    thirty_days_ago = (datetime.now(timezone.utc) - timedelta(days=30)).isoformat()
    new_users_30d = await db.users.count_documents({"created_at": {"$gte": thirty_days_ago}})
    
    # Total transactions
    total_transactions = await db.transactions.count_documents({})
    successful_transactions = await db.transactions.count_documents({"status": "success"})
    pending_transactions = await db.transactions.count_documents({"status": "pending"})
    failed_transactions = await db.transactions.count_documents({"status": "failed"})
    
    # Revenue
    revenue_pipeline = [
        {"$match": {"status": "success"}},
        {"$group": {"_id": None, "total": {"$sum": "$amount"}}}
    ]
    revenue_result = await db.transactions.aggregate(revenue_pipeline).to_list(1)
    total_revenue = revenue_result[0]["total"] if revenue_result else 0
    
    # Transactions by service type
    service_pipeline = [
        {"$match": {"status": "success"}},
        {"$group": {
            "_id": "$provider_code",
            "count": {"$sum": 1},
            "revenue": {"$sum": "$amount"}
        }},
        {"$sort": {"count": -1}}
    ]
    service_stats = await db.transactions.aggregate(service_pipeline).to_list(100)
    
    # Recent transactions
    recent_transactions = await db.transactions.find(
        {}, {"_id": 0}
    ).sort("created_at", -1).limit(10).to_list(10)
    
    # Recent users
    recent_users = await db.users.find(
        {}, {"_id": 0}
    ).sort("created_at", -1).limit(10).to_list(10)
    
    # Daily transaction stats (last 7 days)
    daily_stats = []
    for i in range(7):
        day_start = datetime.now(timezone.utc).replace(hour=0, minute=0, second=0, microsecond=0) - timedelta(days=i)
        day_end = day_start + timedelta(days=1)
        
        day_pipeline = [
            {"$match": {
                "created_at": {"$gte": day_start.isoformat(), "$lt": day_end.isoformat()},
                "status": "success"
            }},
            {"$group": {"_id": None, "count": {"$sum": 1}, "revenue": {"$sum": "$amount"}}}
        ]
        day_result = await db.transactions.aggregate(day_pipeline).to_list(1)
        
        daily_stats.append({
            "date": day_start.strftime("%Y-%m-%d"),
            "day": day_start.strftime("%a"),
            "transactions": day_result[0]["count"] if day_result else 0,
            "revenue": day_result[0]["revenue"] if day_result else 0
        })
    
    daily_stats.reverse()
    
    return {
        "users": {
            "total": total_users,
            "admins": admin_users,
            "new_last_30_days": new_users_30d
        },
        "transactions": {
            "total": total_transactions,
            "successful": successful_transactions,
            "pending": pending_transactions,
            "failed": failed_transactions
        },
        "revenue": {
            "total": total_revenue,
            "currency": "MWK"
        },
        "service_breakdown": service_stats,
        "daily_stats": daily_stats,
        "recent_transactions": recent_transactions,
        "recent_users": recent_users
    }

@api_router.get("/admin/users")
async def get_all_users(
    skip: int = 0,
    limit: int = 50,
    admin_user: dict = Depends(get_admin_user)
):
    """Get all users (admin only)"""
    users = await db.users.find({}, {"_id": 0}).skip(skip).limit(limit).sort("created_at", -1).to_list(limit)
    total = await db.users.count_documents({})
    return {"users": users, "total": total, "skip": skip, "limit": limit}

@api_router.get("/admin/transactions")
async def get_all_transactions(
    skip: int = 0,
    limit: int = 50,
    status: Optional[str] = None,
    provider: Optional[str] = None,
    admin_user: dict = Depends(get_admin_user)
):
    """Get all transactions (admin only)"""
    query = {}
    if status:
        query["status"] = status
    if provider:
        query["provider_code"] = provider
    
    transactions = await db.transactions.find(query, {"_id": 0}).skip(skip).limit(limit).sort("created_at", -1).to_list(limit)
    total = await db.transactions.count_documents(query)
    return {"transactions": transactions, "total": total, "skip": skip, "limit": limit}

@api_router.put("/admin/users/{user_id}/toggle-admin")
async def toggle_user_admin(
    user_id: str,
    admin_user: dict = Depends(get_admin_user)
):
    """Toggle admin status for a user"""
    user = await db.users.find_one({"id": user_id}, {"_id": 0})
    if not user:
        raise HTTPException(status_code=404, detail="User not found")
    
    new_admin_status = not user.get("is_admin", False)
    await db.users.update_one({"id": user_id}, {"$set": {"is_admin": new_admin_status}})
    
    return {"success": True, "user_id": user_id, "is_admin": new_admin_status}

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
    provider = await db.providers.find_one({"code": tx.provider_code}, {"_id": 0})
    if not provider:
        raise HTTPException(status_code=400, detail="Invalid provider")
    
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

# Public endpoint for payment callback
@api_router.get("/transactions/status/{tx_id}")
async def get_transaction_status_public(tx_id: str):
    """Get transaction status (public - for payment callbacks)"""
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
    
    provider = await db.providers.find_one({"code": tx["provider_code"]}, {"_id": 0})
    provider_name = provider["name"] if provider else tx["provider_code"]
    
    description = f"{provider_name} - {tx['account_number']}"
    if tx.get("package_name"):
        description = f"{tx['package_name']} - {tx['account_number']}"
    
    # Check if PayChangu is configured
    if not PAYCHANGU_SECRET_KEY:
        # Demo mode
        logger.info("PayChangu not configured - using demo mode")
        token = generate_token()
        token_units = tx["amount"] / 50
        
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
            "message": "Payment processed (Demo Mode)",
            "transaction": Transaction(**updated_tx),
            "demo_mode": True
        }
    
    # Real PayChangu integration
    try:
        frontend_url = os.environ.get('FRONTEND_URL', 'https://smartpay-utility.preview.emergentagent.com')
        backend_url = os.environ.get('BACKEND_URL', frontend_url)
        
        payload = {
            "amount": str(int(tx["amount"])),
            "currency": "MWK",
            "email": current_user.get("email") or f"{current_user['phone'].replace('+', '')}@myutilities.mw",
            "first_name": current_user.get("full_name", "Customer").split()[0] if current_user.get("full_name") else "Customer",
            "last_name": current_user.get("full_name", "User").split()[-1] if current_user.get("full_name") else "User",
            "callback_url": f"{backend_url}/api/webhook/paychangu",
            "return_url": f"{backend_url}/api/payment/return?transaction_id={transaction_id}",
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

@api_router.post("/webhook/paychangu")
async def handle_paychangu_webhook(payload: dict):
    """Handle PayChangu webhook"""
    logger.info(f"PayChangu webhook: {payload}")
    
    data = payload.get("data", payload)
    reference = data.get("tx_ref") or data.get("reference") or payload.get("tx_ref")
    status = (data.get("status") or payload.get("status", "")).lower()
    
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
            update_data["token"] = generate_token()
            update_data["token_units"] = round(tx["amount"] / 50, 2)
            update_data["completed_at"] = datetime.now(timezone.utc).isoformat()
            
            provider = await db.providers.find_one({"code": tx["provider_code"]}, {"_id": 0})
            if provider and provider.get("type") == "tv":
                update_data["expires_at"] = (datetime.now(timezone.utc) + timedelta(days=30)).isoformat()
        
        await db.transactions.update_one({"reference": reference}, {"$set": update_data})
    
    return {"received": True, "status": new_status}

@api_router.get("/payment/return")
async def payment_return_get(
    tx_ref: Optional[str] = None,
    status: Optional[str] = None,
    transaction_id: Optional[str] = None
):
    """Handle GET redirect from PayChangu"""
    from fastapi.responses import RedirectResponse
    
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
    
    frontend_url = os.environ.get('FRONTEND_URL', 'https://smartpay-utility.preview.emergentagent.com')
    tx_id = tx["id"] if tx else (transaction_id or "")
    redirect_url = f"{frontend_url}/payment/callback?tx={tx_id}&status={status or 'unknown'}"
    
    return RedirectResponse(url=redirect_url, status_code=302)

@api_router.post("/payment/return")
async def payment_return_post(payload: dict = None):
    """Handle POST redirect from PayChangu"""
    from fastapi.responses import RedirectResponse
    
    tx_ref = None
    status = None
    
    if payload:
        tx_ref = payload.get("tx_ref") or payload.get("data", {}).get("tx_ref")
        status = payload.get("status") or payload.get("data", {}).get("status")
    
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
    
    frontend_url = os.environ.get('FRONTEND_URL', 'https://smartpay-utility.preview.emergentagent.com')
    tx_id = tx["id"] if tx else ""
    redirect_url = f"{frontend_url}/payment/callback?tx={tx_id}&status={status or 'unknown'}"
    
    return RedirectResponse(url=redirect_url, status_code=302)

# ============== DASHBOARD ENDPOINTS ==============

@api_router.get("/dashboard/stats")
async def get_dashboard_stats(current_user: dict = Depends(get_current_user)):
    """Get dashboard statistics"""
    pipeline = [
        {"$match": {"user_id": current_user["id"], "status": "success"}},
        {"$group": {"_id": None, "total": {"$sum": "$amount"}, "count": {"$sum": 1}}}
    ]
    
    result = await db.transactions.aggregate(pipeline).to_list(1)
    total_spent = result[0]["total"] if result else 0
    total_tokens = result[0]["count"] if result else 0
    
    recent = await db.transactions.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("created_at", -1).limit(5).to_list(5)
    
    accounts_count = await db.saved_accounts.count_documents({"user_id": current_user["id"]})
    
    # Expiring subscriptions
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
            except Exception:
                pass
    
    return {
        "total_spent": total_spent,
        "total_tokens": total_tokens,
        "saved_accounts": accounts_count,
        "recent_transactions": recent,
        "expiring_subscriptions": expiring_soon
    }

# ============== METER MONITORING ENDPOINTS ==============

# Malawi utility rates (approximate - for demo purposes)
UTILITY_RATES = {
    "ESCOM": {
        "name": "ESCOM Electricity",
        "unit": "kWh",
        "rate_per_kwh": 50.0,  # MWK per kWh (approximate)
        "tiers": [
            {"limit": 100, "rate": 33.20, "label": "Lifeline (0-100 kWh)"},
            {"limit": 200, "rate": 71.59, "label": "Domestic (101-200 kWh)"},
            {"limit": 500, "rate": 117.72, "label": "Standard (201-500 kWh)"},
            {"limit": None, "rate": 147.72, "label": "High Usage (>500 kWh)"}
        ],
        "fixed_charge": 275.0,  # Monthly fixed charge
        "tips": [
            "Switch off appliances when not in use",
            "Use energy-efficient LED bulbs",
            "Unplug devices to avoid phantom loads",
            "Consider prepaid to avoid surprise bills"
        ]
    },
    "LWB": {
        "name": "Lilongwe Water Board",
        "unit": "m³",
        "rate_per_unit": 500.0,  # MWK per cubic meter
        "tiers": [
            {"limit": 10, "rate": 350.0, "label": "Basic (0-10 m³)"},
            {"limit": 30, "rate": 600.0, "label": "Standard (11-30 m³)"},
            {"limit": None, "rate": 850.0, "label": "High Usage (>30 m³)"}
        ],
        "fixed_charge": 1500.0,
        "tips": [
            "Fix leaking taps immediately",
            "Use water-efficient fixtures",
            "Collect rainwater for gardening",
            "Monitor consumption to catch leaks early"
        ]
    },
    "BWB": {
        "name": "Blantyre Water Board",
        "unit": "m³",
        "rate_per_unit": 520.0,
        "tiers": [
            {"limit": 10, "rate": 360.0, "label": "Basic (0-10 m³)"},
            {"limit": 30, "rate": 620.0, "label": "Standard (11-30 m³)"},
            {"limit": None, "rate": 880.0, "label": "High Usage (>30 m³)"}
        ],
        "fixed_charge": 1600.0,
        "tips": [
            "Install water-saving devices",
            "Check for underground leaks",
            "Water plants in early morning or evening",
            "Take shorter showers"
        ]
    },
    "NRWB": {
        "name": "Northern Region Water Board",
        "unit": "m³",
        "rate_per_unit": 480.0,
        "tiers": [
            {"limit": 10, "rate": 330.0, "label": "Basic (0-10 m³)"},
            {"limit": 30, "rate": 580.0, "label": "Standard (11-30 m³)"},
            {"limit": None, "rate": 820.0, "label": "High Usage (>30 m³)"}
        ],
        "fixed_charge": 1400.0,
        "tips": [
            "Monitor your meter regularly",
            "Report leaks to the water board",
            "Use a bucket instead of hose for washing",
            "Install a water tank for backup"
        ]
    }
}

@api_router.get("/meters/dashboard/{account_number}")
async def get_meter_dashboard(
    account_number: str,
    current_user: dict = Depends(get_current_user)
):
    """Get comprehensive meter monitoring dashboard data"""
    
    # Get all transactions for this meter
    transactions = await db.transactions.find({
        "user_id": current_user["id"],
        "account_number": account_number,
        "status": "success",
        "provider_code": {"$in": ["ESCOM", "LWB", "BWB", "NRWB"]}
    }, {"_id": 0}).sort("created_at", -1).to_list(100)
    
    if not transactions:
        raise HTTPException(status_code=404, detail="No transactions found for this meter")
    
    provider_code = transactions[0]["provider_code"]
    rates_info = UTILITY_RATES.get(provider_code, {})
    
    # Calculate totals and averages
    total_spent = sum(tx["amount"] for tx in transactions)
    total_units = sum(tx.get("token_units", 0) for tx in transactions)
    avg_purchase = total_spent / len(transactions) if transactions else 0
    
    # Monthly breakdown (last 12 months)
    monthly_data = {}
    for tx in transactions:
        try:
            tx_date = datetime.fromisoformat(tx["created_at"].replace("Z", "+00:00"))
            month_key = tx_date.strftime("%Y-%m")
            if month_key not in monthly_data:
                monthly_data[month_key] = {"amount": 0, "units": 0, "count": 0}
            monthly_data[month_key]["amount"] += tx["amount"]
            monthly_data[month_key]["units"] += tx.get("token_units", 0)
            monthly_data[month_key]["count"] += 1
        except Exception:
            pass
    
    # Sort and limit to 12 months
    sorted_months = sorted(monthly_data.items(), reverse=True)[:12]
    monthly_history = [
        {
            "month": k,
            "amount": v["amount"],
            "units": v["units"],
            "purchases": v["count"]
        }
        for k, v in reversed(sorted_months)
    ]
    
    # Calculate consumption trends
    if len(monthly_history) >= 2:
        recent_avg = sum(m["amount"] for m in monthly_history[-3:]) / min(3, len(monthly_history))
        older_avg = sum(m["amount"] for m in monthly_history[:-3]) / max(1, len(monthly_history) - 3) if len(monthly_history) > 3 else recent_avg
        trend_percentage = ((recent_avg - older_avg) / older_avg * 100) if older_avg > 0 else 0
    else:
        trend_percentage = 0
    
    # Postpaid estimation (for users on prepaid wanting to know postpaid equivalent)
    monthly_avg_units = total_units / max(1, len(monthly_data))
    estimated_postpaid = 0
    if rates_info.get("tiers"):
        remaining_units = monthly_avg_units
        for tier in rates_info["tiers"]:
            if tier["limit"] is None:
                estimated_postpaid += remaining_units * tier["rate"]
                break
            elif remaining_units > tier["limit"]:
                estimated_postpaid += tier["limit"] * tier["rate"]
                remaining_units -= tier["limit"]
            else:
                estimated_postpaid += remaining_units * tier["rate"]
                break
        estimated_postpaid += rates_info.get("fixed_charge", 0)
    
    # Get saved account details
    saved_account = await db.saved_accounts.find_one({
        "user_id": current_user["id"],
        "account_number": account_number
    }, {"_id": 0})
    
    return {
        "meter": {
            "account_number": account_number,
            "provider_code": provider_code,
            "provider_name": rates_info.get("name", provider_code),
            "nickname": saved_account.get("nickname") if saved_account else None,
            "location": saved_account.get("location") if saved_account else None
        },
        "summary": {
            "total_spent": total_spent,
            "total_units": round(total_units, 2),
            "total_purchases": len(transactions),
            "average_purchase": round(avg_purchase, 2),
            "unit_label": rates_info.get("unit", "units")
        },
        "trend": {
            "percentage": round(trend_percentage, 1),
            "direction": "up" if trend_percentage > 0 else "down" if trend_percentage < 0 else "stable"
        },
        "monthly_history": monthly_history,
        "rates": {
            "tiers": rates_info.get("tiers", []),
            "fixed_charge": rates_info.get("fixed_charge", 0),
            "currency": "MWK"
        },
        "postpaid_comparison": {
            "estimated_monthly_bill": round(estimated_postpaid, 2),
            "prepaid_monthly_avg": round(total_spent / max(1, len(monthly_data)), 2),
            "savings_with_prepaid": round(estimated_postpaid - (total_spent / max(1, len(monthly_data))), 2) if estimated_postpaid > 0 else 0,
            "note": "Prepaid customers avoid fixed charges and pay actual usage rates"
        },
        "tips": rates_info.get("tips", []),
        "recent_transactions": transactions[:5]
    }

@api_router.get("/meters/list")
async def list_user_meters(current_user: dict = Depends(get_current_user)):
    """List all utility meters with usage summary for current user"""
    
    # Get all utility transactions grouped by account number
    pipeline = [
        {
            "$match": {
                "user_id": current_user["id"],
                "status": "success",
                "provider_code": {"$in": ["ESCOM", "LWB", "BWB", "NRWB"]}
            }
        },
        {
            "$group": {
                "_id": {
                    "account_number": "$account_number",
                    "provider_code": "$provider_code"
                },
                "total_spent": {"$sum": "$amount"},
                "total_units": {"$sum": "$token_units"},
                "transaction_count": {"$sum": 1},
                "last_purchase": {"$max": "$created_at"}
            }
        },
        {"$sort": {"last_purchase": -1}}
    ]
    
    meter_stats = await db.transactions.aggregate(pipeline).to_list(100)
    
    # Get saved accounts
    saved_accounts = await db.saved_accounts.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).to_list(100)
    
    saved_map = {a["account_number"]: a for a in saved_accounts}
    
    meters = []
    for stat in meter_stats:
        account_number = stat["_id"]["account_number"]
        provider_code = stat["_id"]["provider_code"]
        saved = saved_map.get(account_number, {})
        rates_info = UTILITY_RATES.get(provider_code, {})
        
        meters.append({
            "account_number": account_number,
            "provider_code": provider_code,
            "provider_name": rates_info.get("name", provider_code),
            "nickname": saved.get("nickname"),
            "location": saved.get("location"),
            "total_spent": stat["total_spent"],
            "total_units": round(stat.get("total_units") or 0, 2),
            "unit_label": rates_info.get("unit", "units"),
            "transaction_count": stat["transaction_count"],
            "last_purchase": stat["last_purchase"]
        })
    
    return {"meters": meters, "total": len(meters)}

@api_router.get("/meters/rates/{provider_code}")
async def get_utility_rates(provider_code: str):
    """Get rate information for a utility provider"""
    rates = UTILITY_RATES.get(provider_code.upper())
    if not rates:
        raise HTTPException(status_code=404, detail="Provider not found")
    return rates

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
    await seed_admin_user()
    logger.info("Application started - Data seeded")

@app.on_event("shutdown")
async def shutdown_db_client():
    client.close()
