"""
Security Enhancement Routes - 2FA, transaction PIN, device management
"""
from fastapi import APIRouter, HTTPException, Depends, Request
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from pydantic import BaseModel
from typing import Optional
from datetime import datetime, timezone, timedelta
import uuid
import secrets
import os
from jose import jwt, JWTError

from utils.pin import hash_pin as bcrypt_hash_pin, verify_pin
from models.schemas import UserSecuritySettings
from utils.database import db

router = APIRouter(prefix="/security", tags=["Security"])

from utils.config import JWT_SECRET, JWT_ALGORITHM, OTP_TIMEOUT_MINUTES, PAYMENT_TIMEOUT_MINUTES
security = HTTPBearer(auto_error=False)

class SetTransactionPinRequest(BaseModel):
    pin: str
    current_pin: str

class VerifyTransactionPinRequest(BaseModel):
    pin: str

class Enable2FARequest(BaseModel):
    method: str = "sms"

class Verify2FARequest(BaseModel):
    code: str

class UpdateSecuritySettingsRequest(BaseModel):
    login_alerts: Optional[bool] = None
    transaction_alerts: Optional[bool] = None
    max_daily_transaction: Optional[float] = None
    max_single_transaction: Optional[float] = None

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

def hash_transaction_pin(pin: str) -> str:
    return bcrypt_hash_pin(pin)

async def get_security_settings(user_id: str):
    """Get or create transaction PIN / 2FA settings."""
    settings = await db.security_settings.find_one({"user_id": user_id}, {"_id": 0})
    if not settings:
        settings = {"id": str(uuid.uuid4()), "user_id": user_id, "transaction_pin_set": False, "transaction_pin_hash": None, "two_factor_enabled": False, "two_factor_method": None, "login_alerts": True, "transaction_alerts": True, "max_daily_transaction": 500000, "max_single_transaction": 100000, "failed_pin_attempts": 0, "pin_locked_until": None, "created_at": datetime.now(timezone.utc).isoformat()}
        await db.security_settings.insert_one(settings)
        settings.pop("_id", None)
    return settings


async def get_fraud_protection_settings(user_id: str) -> dict:
    """Get or create Smart Assistant fraud-protection limits."""
    doc = await db.user_security_settings.find_one({"user_id": user_id}, {"_id": 0})
    if not doc:
        model = UserSecuritySettings(user_id=user_id)
        doc = model.model_dump()
        await db.user_security_settings.insert_one(doc)
    return doc

async def log_security_event(user_id: str, event_type: str, details: dict):
    """Log a security event"""
    event = {"id": str(uuid.uuid4()), "user_id": user_id, "event_type": event_type, "details": details, "created_at": datetime.now(timezone.utc).isoformat()}
    await db.security_events.insert_one(event)

@router.get("/settings")
async def get_security_settings_route(current_user: dict = Depends(get_current_user)):
    """Get security settings (PIN/2FA + Smart Assistant fraud limits)."""
    settings = await get_security_settings(current_user["id"])
    fraud = await get_fraud_protection_settings(current_user["id"])
    return {
        "transaction_pin_set": settings["transaction_pin_set"],
        "two_factor_enabled": settings["two_factor_enabled"],
        "two_factor_method": settings["two_factor_method"],
        "login_alerts": settings["login_alerts"],
        "transaction_alerts": settings["transaction_alerts"],
        "max_daily_transaction": settings["max_daily_transaction"],
        "max_single_transaction": settings["max_single_transaction"],
        "require_confirmation_above": fraud.get("require_confirmation_above", 50000),
        "max_daily_transactions": fraud.get("max_daily_transactions", 10),
        "max_daily_amount": fraud.get("max_daily_amount", 500000),
        "enable_location_check": fraud.get("enable_location_check", True),
        "notify_on_all_transactions": fraud.get("notify_on_all_transactions", True),
    }


@router.put("/settings")
async def update_security_settings(
    current_user: dict = Depends(get_current_user),
    login_alerts: Optional[bool] = None,
    transaction_alerts: Optional[bool] = None,
    max_daily_transaction: Optional[float] = None,
    max_single_transaction: Optional[float] = None,
    require_confirmation_above: Optional[float] = None,
    max_daily_transactions: Optional[int] = None,
    max_daily_amount: Optional[float] = None,
    enable_location_check: Optional[bool] = None,
    notify_on_all_transactions: Optional[bool] = None,
):
    """Update security settings (query params from web/mobile clients)."""
    pin_update: dict = {"updated_at": datetime.now(timezone.utc).isoformat()}
    if login_alerts is not None:
        pin_update["login_alerts"] = login_alerts
    if transaction_alerts is not None:
        pin_update["transaction_alerts"] = transaction_alerts
    if max_daily_transaction is not None:
        pin_update["max_daily_transaction"] = max_daily_transaction
    if max_single_transaction is not None:
        pin_update["max_single_transaction"] = max_single_transaction

    if len(pin_update) > 1:
        await get_security_settings(current_user["id"])
        await db.security_settings.update_one(
            {"user_id": current_user["id"]}, {"$set": pin_update}
        )

    fraud_update: dict = {}
    if require_confirmation_above is not None:
        fraud_update["require_confirmation_above"] = require_confirmation_above
    if max_daily_transactions is not None:
        fraud_update["max_daily_transactions"] = max_daily_transactions
    if max_daily_amount is not None:
        fraud_update["max_daily_amount"] = max_daily_amount
    if enable_location_check is not None:
        fraud_update["enable_location_check"] = enable_location_check
    if notify_on_all_transactions is not None:
        fraud_update["notify_on_all_transactions"] = notify_on_all_transactions

    if fraud_update:
        await get_fraud_protection_settings(current_user["id"])
        await db.user_security_settings.update_one(
            {"user_id": current_user["id"]}, {"$set": fraud_update}
        )

    return {"success": True, "message": "Settings updated"}

@router.post("/transaction-pin/set")
async def set_transaction_pin(request: SetTransactionPinRequest, current_user: dict = Depends(get_current_user)):
    """Set or update transaction PIN"""
    if len(request.pin) < 4 or len(request.pin) > 6 or not request.pin.isdigit():
        raise HTTPException(status_code=400, detail="PIN must be 4-6 digits")
    user = await db.users.find_one({"id": current_user["id"]})
    if not user:
        raise HTTPException(status_code=404, detail="User not found")
    if not verify_pin(request.current_pin, user.get("pin_hash", "")):
        raise HTTPException(status_code=401, detail="Invalid current PIN")
    pin_hash = hash_transaction_pin(request.pin)
    await get_security_settings(current_user["id"])
    await db.security_settings.update_one({"user_id": current_user["id"]}, {"$set": {"transaction_pin_set": True, "transaction_pin_hash": pin_hash, "failed_pin_attempts": 0, "updated_at": datetime.now(timezone.utc).isoformat()}})
    await log_security_event(current_user["id"], "transaction_pin_set", {"action": "set"})
    return {"success": True, "message": "Transaction PIN set successfully"}

@router.post("/transaction-pin/verify")
async def verify_transaction_pin(request: VerifyTransactionPinRequest, current_user: dict = Depends(get_current_user)):
    """Verify transaction PIN"""
    settings = await get_security_settings(current_user["id"])
    if not settings["transaction_pin_set"]:
        raise HTTPException(status_code=400, detail="Transaction PIN not set")
    if settings.get("pin_locked_until"):
        locked_until = datetime.fromisoformat(settings["pin_locked_until"].replace('Z', '+00:00'))
        if datetime.now(timezone.utc) < locked_until:
            remaining = (locked_until - datetime.now(timezone.utc)).seconds // 60
            raise HTTPException(status_code=423, detail=f"PIN locked. Try again in {remaining} minutes")
    if not verify_pin(request.pin, settings.get("transaction_pin_hash", "")):
        failed_attempts = settings.get("failed_pin_attempts", 0) + 1
        update_data = {"failed_pin_attempts": failed_attempts}
        if failed_attempts >= 5:
            lock_until = datetime.now(timezone.utc) + timedelta(minutes=30)
            update_data["pin_locked_until"] = lock_until.isoformat()
            await log_security_event(current_user["id"], "pin_locked", {"attempts": failed_attempts})
        await db.security_settings.update_one({"user_id": current_user["id"]}, {"$set": update_data})
        remaining = max(0, 5 - failed_attempts)
        raise HTTPException(status_code=401, detail=f"Invalid PIN. {remaining} attempts remaining")
    await db.security_settings.update_one({"user_id": current_user["id"]}, {"$set": {"failed_pin_attempts": 0, "pin_locked_until": None}})
    verification_token = secrets.token_urlsafe(32)
    expires_at = datetime.now(timezone.utc) + timedelta(minutes=PAYMENT_TIMEOUT_MINUTES)
    await db.pin_verifications.insert_one({"user_id": current_user["id"], "token": verification_token, "expires_at": expires_at.isoformat(), "created_at": datetime.now(timezone.utc).isoformat()})
    return {"success": True, "verification_token": verification_token, "expires_in": PAYMENT_TIMEOUT_MINUTES * 60}

async def require_transaction_pin(
    user_id: str,
    pin: Optional[str] = None,
    verification_token: Optional[str] = None,
) -> None:
    """
    Enforce the in-app payment PIN before spending wallet funds.
    Accepts either the raw PIN or a token from /security/transaction-pin/verify.
    Raises HTTPException when verification fails.
    """
    settings = await get_security_settings(user_id)
    if not settings.get("transaction_pin_set"):
        raise HTTPException(
            status_code=403,
            detail="Payment PIN required. Set your payment PIN in Security settings before paying from your wallet.",
        )

    if verification_token:
        record = await db.pin_verifications.find_one(
            {"user_id": user_id, "token": verification_token}, {"_id": 0}
        )
        if record:
            expires_at = datetime.fromisoformat(record["expires_at"].replace('Z', '+00:00'))
            if datetime.now(timezone.utc) <= expires_at:
                # Single-use token
                await db.pin_verifications.delete_one({"user_id": user_id, "token": verification_token})
                return
        raise HTTPException(status_code=401, detail="Payment PIN verification expired. Verify your PIN again.")

    if not pin:
        raise HTTPException(status_code=401, detail="Payment PIN is required for wallet payments")

    if settings.get("pin_locked_until"):
        locked_until = datetime.fromisoformat(settings["pin_locked_until"].replace('Z', '+00:00'))
        if datetime.now(timezone.utc) < locked_until:
            remaining = (locked_until - datetime.now(timezone.utc)).seconds // 60
            raise HTTPException(status_code=423, detail=f"PIN locked. Try again in {remaining} minutes")

    if not verify_pin(pin, settings.get("transaction_pin_hash", "")):
        failed_attempts = settings.get("failed_pin_attempts", 0) + 1
        update_data = {"failed_pin_attempts": failed_attempts}
        if failed_attempts >= 5:
            lock_until = datetime.now(timezone.utc) + timedelta(minutes=30)
            update_data["pin_locked_until"] = lock_until.isoformat()
            await log_security_event(user_id, "pin_locked", {"attempts": failed_attempts})
        await db.security_settings.update_one({"user_id": user_id}, {"$set": update_data})
        remaining = max(0, 5 - failed_attempts)
        raise HTTPException(status_code=401, detail=f"Invalid payment PIN. {remaining} attempts remaining")

    await db.security_settings.update_one(
        {"user_id": user_id},
        {"$set": {"failed_pin_attempts": 0, "pin_locked_until": None}},
    )


@router.post("/2fa/enable")
async def enable_2fa(request: Enable2FARequest, current_user: dict = Depends(get_current_user)):
    """Enable two-factor authentication"""
    if request.method not in ["sms", "email"]:
        raise HTTPException(status_code=400, detail="Invalid 2FA method")
    code = ''.join([str(secrets.randbelow(10)) for _ in range(6)])
    # Global OTP timer — same expiry as every other OTP on the platform
    expires_at = datetime.now(timezone.utc) + timedelta(minutes=OTP_TIMEOUT_MINUTES)
    await db.two_factor_codes.insert_one({"user_id": current_user["id"], "code": code, "method": request.method, "purpose": "enable_2fa", "expires_at": expires_at.isoformat(), "created_at": datetime.now(timezone.utc).isoformat()})
    return {"success": True, "message": f"Verification code sent via {request.method}", "dev_code": code, "expires_in": OTP_TIMEOUT_MINUTES * 60, "expires_in_seconds": OTP_TIMEOUT_MINUTES * 60}

@router.post("/2fa/verify")
async def verify_2fa(request: Verify2FARequest, current_user: dict = Depends(get_current_user)):
    """Verify 2FA code and enable"""
    code_record = await db.two_factor_codes.find_one({"user_id": current_user["id"], "code": request.code, "purpose": "enable_2fa"}, {"_id": 0})
    if not code_record:
        raise HTTPException(status_code=401, detail="Invalid verification code")
    expires_at = datetime.fromisoformat(code_record["expires_at"].replace('Z', '+00:00'))
    if datetime.now(timezone.utc) > expires_at:
        raise HTTPException(status_code=401, detail="Verification code expired")
    await get_security_settings(current_user["id"])
    await db.security_settings.update_one({"user_id": current_user["id"]}, {"$set": {"two_factor_enabled": True, "two_factor_method": code_record["method"], "updated_at": datetime.now(timezone.utc).isoformat()}})
    await log_security_event(current_user["id"], "2fa_enabled", {"method": code_record["method"]})
    await db.two_factor_codes.delete_many({"user_id": current_user["id"], "purpose": "enable_2fa"})
    return {"success": True, "message": "Two-factor authentication enabled"}

@router.post("/2fa/disable")
async def disable_2fa(current_user: dict = Depends(get_current_user)):
    """Disable two-factor authentication"""
    await get_security_settings(current_user["id"])
    await db.security_settings.update_one({"user_id": current_user["id"]}, {"$set": {"two_factor_enabled": False, "two_factor_method": None, "updated_at": datetime.now(timezone.utc).isoformat()}})
    await log_security_event(current_user["id"], "2fa_disabled", {})
    return {"success": True, "message": "Two-factor authentication disabled"}

@router.get("/events")
async def get_security_events(limit: int = 50, current_user: dict = Depends(get_current_user)):
    """Get security event history"""
    events = await db.security_events.find({"user_id": current_user["id"]}, {"_id": 0}).sort("created_at", -1).limit(limit).to_list(limit)
    return events

@router.get("/devices")
async def get_devices(current_user: dict = Depends(get_current_user)):
    """Get logged-in devices"""
    devices = await db.user_devices.find({"user_id": current_user["id"], "active": True}, {"_id": 0}).sort("last_active", -1).to_list(20)
    return devices

@router.delete("/devices/{device_id}")
async def remove_device(device_id: str, current_user: dict = Depends(get_current_user)):
    """Remove/logout a device"""
    result = await db.user_devices.update_one({"id": device_id, "user_id": current_user["id"]}, {"$set": {"active": False, "logged_out_at": datetime.now(timezone.utc).isoformat()}})
    if result.modified_count == 0:
        raise HTTPException(status_code=404, detail="Device not found")
    await log_security_event(current_user["id"], "device_removed", {"device_id": device_id})
    return {"success": True, "message": "Device logged out"}

@router.get("/fraud-alerts")
async def get_fraud_alerts(current_user: dict = Depends(get_current_user)):
    """Get fraud alerts"""
    alerts = await db.fraud_alerts.find({"user_id": current_user["id"]}, {"_id": 0}).sort("created_at", -1).limit(20).to_list(20)
    return alerts

@router.put("/fraud-alerts/{alert_id}/dismiss")
async def dismiss_fraud_alert(alert_id: str, current_user: dict = Depends(get_current_user)):
    """Dismiss a fraud alert"""
    result = await db.fraud_alerts.update_one({"id": alert_id, "user_id": current_user["id"]}, {"$set": {"dismissed": True, "dismissed_at": datetime.now(timezone.utc).isoformat()}})
    if result.modified_count == 0:
        raise HTTPException(status_code=404, detail="Alert not found")
    return {"success": True}

async def check_transaction_limits(user_id: str, amount: float) -> dict:
    """Check if transaction is within limits"""
    settings = await get_security_settings(user_id)
    if amount > settings["max_single_transaction"]:
        return {"allowed": False, "reason": f"Exceeds single transaction limit of MWK {settings['max_single_transaction']:,.0f}"}
    today_start = datetime.now(timezone.utc).replace(hour=0, minute=0, second=0, microsecond=0)
    pipeline = [{"$match": {"user_id": user_id, "status": "success", "created_at": {"$gte": today_start.isoformat()}}}, {"$group": {"_id": None, "total": {"$sum": "$amount"}}}]
    result = await db.transactions.aggregate(pipeline).to_list(1)
    today_total = result[0]["total"] if result else 0
    if today_total + amount > settings["max_daily_transaction"]:
        return {"allowed": False, "reason": f"Would exceed daily limit of MWK {settings['max_daily_transaction']:,.0f}"}
    return {"allowed": True}

def init_router(database=None, auth_dependency=None):
    return router
