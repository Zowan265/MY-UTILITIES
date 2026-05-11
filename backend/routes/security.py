"""
Security Enhancement Routes
- Transaction PIN
- Two-factor authentication
- Device management
- Login alerts
- Suspicious activity detection
"""
from fastapi import APIRouter, Depends, HTTPException, Request
from pydantic import BaseModel
from typing import Optional, List
from datetime import datetime, timezone, timedelta
import uuid
import hashlib
import secrets

router = APIRouter(prefix="/security", tags=["Security"])

# Models
class SetTransactionPinRequest(BaseModel):
    pin: str  # 4-6 digit PIN
    current_password: str  # Current login PIN for verification

class VerifyTransactionPinRequest(BaseModel):
    pin: str

class Enable2FARequest(BaseModel):
    method: str = "sms"  # sms, email, authenticator

class Verify2FARequest(BaseModel):
    code: str

class UpdateSecuritySettingsRequest(BaseModel):
    login_alerts: Optional[bool] = None
    transaction_alerts: Optional[bool] = None
    suspicious_activity_alerts: Optional[bool] = None
    max_daily_transaction: Optional[float] = None
    max_single_transaction: Optional[float] = None

# Dependency injection
db = None
get_current_user = None

def init_router(database, auth_dependency):
    global db, get_current_user
    db = database
    get_current_user = auth_dependency
    return router

# Helper functions
def hash_pin(pin: str) -> str:
    """Hash a PIN using SHA256"""
    return hashlib.sha256(pin.encode()).hexdigest()

def generate_2fa_code() -> str:
    """Generate a 6-digit 2FA code"""
    return ''.join([str(secrets.randbelow(10)) for _ in range(6)])

async def get_user_security_settings(user_id: str):
    """Get or create security settings for user"""
    settings = await db.security_settings.find_one({"user_id": user_id}, {"_id": 0})
    if not settings:
        settings = {
            "id": str(uuid.uuid4()),
            "user_id": user_id,
            "transaction_pin_set": False,
            "transaction_pin_hash": None,
            "two_factor_enabled": False,
            "two_factor_method": None,
            "login_alerts": True,
            "transaction_alerts": True,
            "suspicious_activity_alerts": True,
            "max_daily_transaction": 500000,
            "max_single_transaction": 100000,
            "failed_pin_attempts": 0,
            "pin_locked_until": None,
            "created_at": datetime.now(timezone.utc).isoformat()
        }
        await db.security_settings.insert_one(settings)
        settings.pop("_id", None)
    return settings

async def log_security_event(user_id: str, event_type: str, details: dict, request: Request = None):
    """Log a security event"""
    event = {
        "id": str(uuid.uuid4()),
        "user_id": user_id,
        "event_type": event_type,
        "details": details,
        "ip_address": request.client.host if request else None,
        "user_agent": request.headers.get("user-agent") if request else None,
        "created_at": datetime.now(timezone.utc).isoformat()
    }
    await db.security_events.insert_one(event)
    return event

# Routes - Transaction PIN
@router.post("/transaction-pin/set")
async def set_transaction_pin(
    request: SetTransactionPinRequest,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Set or update transaction PIN"""
    if len(request.pin) < 4 or len(request.pin) > 6 or not request.pin.isdigit():
        raise HTTPException(status_code=400, detail="PIN must be 4-6 digits")
    
    import bcrypt
    user = await db.users.find_one({"id": current_user["id"]})
    if not user or not bcrypt.checkpw(request.current_password.encode(), user["pin"].encode()):
        raise HTTPException(status_code=401, detail="Invalid current PIN")
    
    pin_hash = hash_pin(request.pin)
    
    await db.security_settings.update_one(
        {"user_id": current_user["id"]},
        {
            "$set": {
                "transaction_pin_set": True,
                "transaction_pin_hash": pin_hash,
                "failed_pin_attempts": 0,
                "updated_at": datetime.now(timezone.utc).isoformat()
            }
        },
        upsert=True
    )
    
    await log_security_event(current_user["id"], "transaction_pin_set", {"action": "set"})
    
    return {"success": True, "message": "Transaction PIN set successfully"}

@router.post("/transaction-pin/verify")
async def verify_transaction_pin(
    request: VerifyTransactionPinRequest,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Verify transaction PIN before sensitive operations"""
    settings = await get_user_security_settings(current_user["id"])
    
    if not settings["transaction_pin_set"]:
        raise HTTPException(status_code=400, detail="Transaction PIN not set")
    
    if settings.get("pin_locked_until"):
        locked_until = datetime.fromisoformat(settings["pin_locked_until"].replace('Z', '+00:00'))
        if datetime.now(timezone.utc) < locked_until:
            remaining = (locked_until - datetime.now(timezone.utc)).seconds // 60
            raise HTTPException(status_code=423, detail=f"PIN locked. Try again in {remaining} minutes")
    
    pin_hash = hash_pin(request.pin)
    if pin_hash != settings["transaction_pin_hash"]:
        failed_attempts = settings.get("failed_pin_attempts", 0) + 1
        update_data = {"failed_pin_attempts": failed_attempts}
        
        if failed_attempts >= 5:
            lock_until = datetime.now(timezone.utc) + timedelta(minutes=30)
            update_data["pin_locked_until"] = lock_until.isoformat()
            await log_security_event(current_user["id"], "pin_locked", {"attempts": failed_attempts})
        
        await db.security_settings.update_one(
            {"user_id": current_user["id"]},
            {"$set": update_data}
        )
        
        remaining_attempts = max(0, 5 - failed_attempts)
        raise HTTPException(status_code=401, detail=f"Invalid PIN. {remaining_attempts} attempts remaining")
    
    await db.security_settings.update_one(
        {"user_id": current_user["id"]},
        {"$set": {"failed_pin_attempts": 0, "pin_locked_until": None}}
    )
    
    verification_token = secrets.token_urlsafe(32)
    expires_at = datetime.now(timezone.utc) + timedelta(minutes=5)
    
    await db.pin_verifications.insert_one({
        "user_id": current_user["id"],
        "token": verification_token,
        "expires_at": expires_at.isoformat(),
        "created_at": datetime.now(timezone.utc).isoformat()
    })
    
    return {
        "success": True,
        "verification_token": verification_token,
        "expires_in": 300
    }

# Routes - Two-Factor Authentication
@router.post("/2fa/enable")
async def enable_2fa(
    request: Enable2FARequest,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Enable two-factor authentication"""
    if request.method not in ["sms", "email"]:
        raise HTTPException(status_code=400, detail="Invalid 2FA method")
    
    code = generate_2fa_code()
    expires_at = datetime.now(timezone.utc) + timedelta(minutes=10)
    
    await db.two_factor_codes.insert_one({
        "user_id": current_user["id"],
        "code": code,
        "method": request.method,
        "purpose": "enable_2fa",
        "expires_at": expires_at.isoformat(),
        "created_at": datetime.now(timezone.utc).isoformat()
    })
    
    return {
        "success": True,
        "message": f"Verification code sent via {request.method}",
        "dev_code": code,
        "expires_in": 600
    }

@router.post("/2fa/verify")
async def verify_2fa(
    request: Verify2FARequest,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Verify 2FA code and enable"""
    code_record = await db.two_factor_codes.find_one({
        "user_id": current_user["id"],
        "code": request.code,
        "purpose": "enable_2fa"
    }, {"_id": 0})
    
    if not code_record:
        raise HTTPException(status_code=401, detail="Invalid verification code")
    
    expires_at = datetime.fromisoformat(code_record["expires_at"].replace('Z', '+00:00'))
    if datetime.now(timezone.utc) > expires_at:
        raise HTTPException(status_code=401, detail="Verification code expired")
    
    await db.security_settings.update_one(
        {"user_id": current_user["id"]},
        {"$set": {
            "two_factor_enabled": True,
            "two_factor_method": code_record["method"],
            "updated_at": datetime.now(timezone.utc).isoformat()
        }},
        upsert=True
    )
    
    await log_security_event(current_user["id"], "2fa_enabled", {"method": code_record["method"]})
    
    return {"success": True, "message": "Two-factor authentication enabled"}

# Routes - Device Management
@router.get("/devices")
async def get_devices(current_user: dict = Depends(lambda: get_current_user)):
    """Get all logged-in devices"""
    devices = await db.user_devices.find(
        {"user_id": current_user["id"], "active": True},
        {"_id": 0}
    ).sort("last_active", -1).to_list(20)
    
    return devices

@router.delete("/devices/{device_id}")
async def remove_device(
    device_id: str,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Remove/logout a device"""
    result = await db.user_devices.update_one(
        {"id": device_id, "user_id": current_user["id"]},
        {"$set": {"active": False, "logged_out_at": datetime.now(timezone.utc).isoformat()}}
    )
    
    if result.modified_count == 0:
        raise HTTPException(status_code=404, detail="Device not found")
    
    await db.auth_tokens.delete_many({"device_id": device_id})
    await log_security_event(current_user["id"], "device_removed", {"device_id": device_id})
    
    return {"success": True, "message": "Device logged out"}

@router.delete("/devices")
async def logout_all_devices(current_user: dict = Depends(lambda: get_current_user)):
    """Logout all devices"""
    await db.user_devices.update_many(
        {"user_id": current_user["id"]},
        {"$set": {"active": False, "logged_out_at": datetime.now(timezone.utc).isoformat()}}
    )
    
    await db.auth_tokens.delete_many({"user_id": current_user["id"]})
    await log_security_event(current_user["id"], "all_devices_logged_out", {})
    
    return {"success": True, "message": "All devices logged out"}

# Routes - Security Settings
@router.get("/settings")
async def get_security_settings_route(current_user: dict = Depends(lambda: get_current_user)):
    """Get security settings"""
    settings = await get_user_security_settings(current_user["id"])
    
    return {
        "transaction_pin_set": settings["transaction_pin_set"],
        "two_factor_enabled": settings["two_factor_enabled"],
        "two_factor_method": settings["two_factor_method"],
        "login_alerts": settings["login_alerts"],
        "transaction_alerts": settings["transaction_alerts"],
        "suspicious_activity_alerts": settings["suspicious_activity_alerts"],
        "max_daily_transaction": settings["max_daily_transaction"],
        "max_single_transaction": settings["max_single_transaction"]
    }

@router.put("/settings")
async def update_security_settings(
    request: UpdateSecuritySettingsRequest,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Update security settings"""
    update_data = {"updated_at": datetime.now(timezone.utc).isoformat()}
    
    if request.login_alerts is not None:
        update_data["login_alerts"] = request.login_alerts
    if request.transaction_alerts is not None:
        update_data["transaction_alerts"] = request.transaction_alerts
    if request.suspicious_activity_alerts is not None:
        update_data["suspicious_activity_alerts"] = request.suspicious_activity_alerts
    if request.max_daily_transaction is not None:
        update_data["max_daily_transaction"] = request.max_daily_transaction
    if request.max_single_transaction is not None:
        update_data["max_single_transaction"] = request.max_single_transaction
    
    await db.security_settings.update_one(
        {"user_id": current_user["id"]},
        {"$set": update_data},
        upsert=True
    )
    
    return {"success": True, "message": "Settings updated"}

# Routes - Security Events
@router.get("/events")
async def get_security_events(
    limit: int = 50,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Get security event history"""
    events = await db.security_events.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("created_at", -1).limit(limit).to_list(limit)
    
    return events

# Routes - Fraud Alerts
@router.get("/fraud-alerts")
async def get_fraud_alerts(current_user: dict = Depends(lambda: get_current_user)):
    """Get fraud alerts for user"""
    alerts = await db.fraud_alerts.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("created_at", -1).limit(20).to_list(20)
    
    return alerts

@router.put("/fraud-alerts/{alert_id}/dismiss")
async def dismiss_fraud_alert(
    alert_id: str,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Dismiss a fraud alert"""
    result = await db.fraud_alerts.update_one(
        {"id": alert_id, "user_id": current_user["id"]},
        {"$set": {"dismissed": True, "dismissed_at": datetime.now(timezone.utc).isoformat()}}
    )
    
    if result.modified_count == 0:
        raise HTTPException(status_code=404, detail="Alert not found")
    
    return {"success": True}

# Helper function to check transaction limits
async def check_transaction_limits(user_id: str, amount: float) -> dict:
    """Check if transaction is within limits"""
    settings = await get_user_security_settings(user_id)
    
    if amount > settings["max_single_transaction"]:
        return {
            "allowed": False,
            "reason": f"Amount exceeds single transaction limit of MWK {settings['max_single_transaction']:,.0f}"
        }
    
    today_start = datetime.now(timezone.utc).replace(hour=0, minute=0, second=0, microsecond=0)
    pipeline = [
        {
            "$match": {
                "user_id": user_id,
                "status": "success",
                "created_at": {"$gte": today_start.isoformat()}
            }
        },
        {"$group": {"_id": None, "total": {"$sum": "$amount"}}}
    ]
    result = await db.transactions.aggregate(pipeline).to_list(1)
    today_total = result[0]["total"] if result else 0
    
    if today_total + amount > settings["max_daily_transaction"]:
        return {
            "allowed": False,
            "reason": f"Would exceed daily limit of MWK {settings['max_daily_transaction']:,.0f}"
        }
    
    return {"allowed": True}
