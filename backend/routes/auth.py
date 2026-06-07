"""
Authentication Routes
"""
import uuid
import logging
from datetime import datetime, timezone, timedelta
from fastapi import APIRouter, HTTPException, Depends

from models.schemas import (
    LoginRequest, RegisterRequest, OTPVerify, ForgotPINRequest, 
    ResetPINRequest, PINSetup, TokenResponse, UserResponse
)
from utils.database import db
from utils.auth import (
    get_current_user,
    create_jwt_token,
    generate_otp,
    assert_not_locked,
    record_failed_login,
    clear_login_attempts,
)
from utils.config import OTP_TIMEOUT_MINUTES, PASSWORD_RESET_TIMEOUT_MINUTES, ALLOW_DEV_OTP
from utils.pin import hash_pin, verify_pin, needs_rehash
from utils.user_crypto import (
    decrypt_user_for_api,
    find_user_by_identifier,
    prepare_user_for_storage,
    user_exists_email_or_phone,
)
from services.email_service import send_otp_email

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/auth", tags=["Authentication"])


def normalize_identifier(identifier: str) -> tuple:
    """Normalize email or phone and return (type, normalized_value)"""
    identifier = identifier.strip().lower()
    
    if "@" in identifier:
        return ("email", identifier)
    
    phone = identifier.replace(" ", "").replace("-", "")
    if not phone.startswith("+"):
        phone = "+265" + phone.lstrip("0")
    return ("phone", phone)


@router.post("/login", response_model=TokenResponse)
async def login(request: LoginRequest):
    """Login with email/phone and PIN"""
    id_type, identifier = normalize_identifier(request.identifier)
    await assert_not_locked(identifier)
    
    user = await find_user_by_identifier(id_type, identifier)
    
    if not user:
        raise HTTPException(status_code=404, detail="Account not found. Please create an account first.")
    
    if not user.get("pin_hash"):
        raise HTTPException(status_code=400, detail="PIN not set. Please reset your PIN.")
    
    if not verify_pin(request.pin, user.get("pin_hash", "")):
        await record_failed_login(identifier)
        raise HTTPException(status_code=401, detail="Invalid PIN. Please try again.")

    await clear_login_attempts(identifier)

    if needs_rehash(user.get("pin_hash", "")):
        await db.users.update_one(
            {"id": user["id"]},
            {"$set": {"pin_hash": hash_pin(request.pin)}},
        )
    
    user_plain = decrypt_user_for_api(user)
    token = create_jwt_token(
        user["id"],
        user_plain.get("phone") or user_plain.get("email"),
        user.get("is_admin", False),
    )
    
    return TokenResponse(
        access_token=token,
        user=UserResponse(**{k: v for k, v in user_plain.items() if k != "pin_hash"}),
    )


@router.post("/register")
async def register(request: RegisterRequest):
    """Register a new user account"""
    if not request.email and not request.phone:
        raise HTTPException(status_code=400, detail="Email or phone number is required")
    
    if not request.full_name or len(request.full_name.strip()) < 2:
        raise HTTPException(status_code=400, detail="Full name is required")
    
    if not request.pin or len(request.pin) < 4 or len(request.pin) > 6:
        raise HTTPException(status_code=400, detail="PIN must be 4-6 digits")
    
    if not request.pin.isdigit():
        raise HTTPException(status_code=400, detail="PIN must contain only numbers")
    
    email = request.email.strip().lower() if request.email else None
    phone = None
    if request.phone:
        _, phone = normalize_identifier(request.phone)
    
    email_taken, phone_taken = await user_exists_email_or_phone(email, phone)
    if email_taken:
        raise HTTPException(status_code=400, detail="An account with this email already exists")
    if phone_taken:
        raise HTTPException(status_code=400, detail="An account with this phone number already exists")
    
    otp_code = generate_otp()
    expires_at = datetime.now(timezone.utc) + timedelta(minutes=OTP_TIMEOUT_MINUTES)
    
    identifier = email or phone
    
    await db.otp_codes.update_one(
        {"identifier": identifier},
        {"$set": {
            "identifier": identifier,
            "code": otp_code,
            "purpose": "register",
            "expires_at": expires_at.isoformat(),
            "verified": False,
            "user_data": {
                "email": email,
                "phone": phone,
                "full_name": request.full_name.strip(),
                "pin": request.pin
            },
            "created_at": datetime.now(timezone.utc).isoformat()
        }},
        upsert=True
    )
    
    if ALLOW_DEV_OTP:
        logger.info(f"Registration OTP for {identifier}: {otp_code}")
    else:
        logger.info(f"Registration OTP sent for {identifier}")
    
    email_sent = False
    if email:
        email_sent = send_otp_email(email, otp_code, "registration")
        if email_sent:
            logger.info(f"OTP email sent successfully to {email}")
    
    response = {
        "success": True,
        "message": f"Verification code sent to {identifier}",
        "identifier": identifier,
        "expires_in_seconds": OTP_TIMEOUT_MINUTES * 60,
        "email_sent": email_sent
    }
    
    if ALLOW_DEV_OTP and not email_sent:
        response["dev_otp"] = otp_code
    
    return response


@router.get("/otp-status/{identifier}")
async def get_otp_status(identifier: str):
    """Get OTP status and remaining time for the caller's own pending verification."""
    try:
        _, normalized = normalize_identifier(identifier)
    except Exception:
        return {"active": False, "message": "No OTP found"}

    otp_record = await db.otp_codes.find_one({"identifier": normalized}, {"_id": 0, "expires_at": 1})

    if not otp_record:
        return {"active": False, "message": "No OTP found"}

    expires_at = datetime.fromisoformat(otp_record["expires_at"])
    now = datetime.now(timezone.utc)

    if now > expires_at:
        return {"active": False, "expired": True, "message": "OTP expired"}

    remaining_seconds = max(0, int((expires_at - now).total_seconds()))

    return {
        "active": True,
        "remaining_seconds": remaining_seconds,
    }


@router.post("/resend-otp")
async def resend_otp(identifier: str):
    """Resend OTP for registration or reset"""
    id_type, normalized = normalize_identifier(identifier)
    
    otp_record = await db.otp_codes.find_one({"identifier": normalized}, {"_id": 0})
    
    if not otp_record:
        raise HTTPException(status_code=400, detail="No pending verification found. Please start again.")
    
    new_otp = generate_otp()
    purpose = otp_record.get("purpose", "register")
    timeout_minutes = PASSWORD_RESET_TIMEOUT_MINUTES if purpose == "reset_pin" else OTP_TIMEOUT_MINUTES
    new_expires = datetime.now(timezone.utc) + timedelta(minutes=timeout_minutes)
    
    await db.otp_codes.update_one(
        {"identifier": normalized},
        {"$set": {
            "code": new_otp,
            "expires_at": new_expires.isoformat(),
            "created_at": datetime.now(timezone.utc).isoformat()
        }}
    )
    
    if ALLOW_DEV_OTP:
        logger.info(f"Resent OTP for {normalized}: {new_otp}")
    else:
        logger.info(f"Resent OTP for {normalized}")

    result = {
        "success": True,
        "message": "New verification code sent",
        "expires_in_seconds": timeout_minutes * 60,
    }
    if ALLOW_DEV_OTP:
        result["dev_otp"] = new_otp
    return result


@router.post("/verify-registration", response_model=TokenResponse)
async def verify_registration(request: OTPVerify):
    """Verify OTP and complete registration"""
    id_type, identifier = normalize_identifier(request.identifier)
    
    otp_record = await db.otp_codes.find_one({"identifier": identifier}, {"_id": 0})
    
    if not otp_record:
        raise HTTPException(status_code=400, detail="No verification code found. Please register again.")
    
    if otp_record.get("purpose") != "register":
        raise HTTPException(status_code=400, detail="Invalid verification code")
    
    expires_at = datetime.fromisoformat(otp_record["expires_at"])
    if datetime.now(timezone.utc) > expires_at:
        raise HTTPException(status_code=400, detail="Verification code expired. Please register again.")
    
    if otp_record["code"] != request.code:
        raise HTTPException(status_code=400, detail="Invalid verification code")
    
    user_data = otp_record.get("user_data", {})
    
    pin_hash = hash_pin(user_data["pin"])
    
    user = prepare_user_for_storage({
        "id": str(uuid.uuid4()),
        "email": user_data.get("email"),
        "phone": user_data.get("phone"),
        "full_name": user_data.get("full_name", ""),
        "created_at": datetime.now(timezone.utc).isoformat(),
        "is_verified": True,
        "is_admin": False,
        "pin_hash": pin_hash,
    })
    
    await db.users.insert_one(user)
    await db.otp_codes.delete_one({"identifier": identifier})
    
    user_plain = decrypt_user_for_api(user)
    token = create_jwt_token(user["id"], user_plain.get("phone") or user_plain.get("email"), False)
    
    return TokenResponse(
        access_token=token,
        user=UserResponse(**{k: v for k, v in user_plain.items() if k != "pin_hash"}),
    )


@router.post("/forgot-pin")
async def forgot_pin(request: ForgotPINRequest):
    """Send OTP to reset PIN"""
    id_type, identifier = normalize_identifier(request.identifier)
    
    user = await find_user_by_identifier(id_type, identifier)
    
    if not user:
        raise HTTPException(status_code=404, detail="Account not found")
    
    user_plain = decrypt_user_for_api(user)
    otp_code = generate_otp()
    expires_at = datetime.now(timezone.utc) + timedelta(minutes=PASSWORD_RESET_TIMEOUT_MINUTES)
    
    await db.otp_codes.update_one(
        {"identifier": identifier},
        {"$set": {
            "identifier": identifier,
            "code": otp_code,
            "purpose": "reset_pin",
            "expires_at": expires_at.isoformat(),
            "verified": False,
            "user_id": user["id"],
            "created_at": datetime.now(timezone.utc).isoformat()
        }},
        upsert=True
    )
    
    if ALLOW_DEV_OTP:
        logger.info(f"Reset PIN OTP for {identifier}: {otp_code}")
    else:
        logger.info(f"Reset PIN OTP requested for {identifier}")
    
    email_sent = False
    if user_plain.get("email"):
        email_sent = send_otp_email(user_plain["email"], otp_code, "password_reset")
        if email_sent:
            logger.info(f"Reset PIN OTP email sent to {user_plain['email']}")
    
    response = {
        "success": True,
        "message": f"Reset code sent to {identifier}",
        "identifier": identifier,
        "expires_in_seconds": PASSWORD_RESET_TIMEOUT_MINUTES * 60,
    }
    
    if ALLOW_DEV_OTP and not email_sent:
        response["dev_otp"] = otp_code
    
    return response


@router.post("/reset-pin", response_model=TokenResponse)
async def reset_pin(request: ResetPINRequest):
    """Reset PIN with OTP verification"""
    id_type, identifier = normalize_identifier(request.identifier)
    
    if not request.new_pin or len(request.new_pin) < 4 or len(request.new_pin) > 6:
        raise HTTPException(status_code=400, detail="PIN must be 4-6 digits")
    
    if not request.new_pin.isdigit():
        raise HTTPException(status_code=400, detail="PIN must contain only numbers")
    
    otp_record = await db.otp_codes.find_one({"identifier": identifier}, {"_id": 0})
    
    if not otp_record or otp_record.get("purpose") != "reset_pin":
        raise HTTPException(status_code=400, detail="No reset code found. Please request a new one.")
    
    expires_at = datetime.fromisoformat(otp_record["expires_at"])
    if datetime.now(timezone.utc) > expires_at:
        raise HTTPException(status_code=400, detail="Reset code expired. Please request a new one.")
    
    if otp_record["code"] != request.code:
        raise HTTPException(status_code=400, detail="Invalid reset code")
    
    await db.users.update_one(
        {"id": otp_record["user_id"]},
        {"$set": {"pin_hash": hash_pin(request.new_pin)}}
    )
    
    await db.otp_codes.delete_one({"identifier": identifier})
    
    user = await db.users.find_one({"id": otp_record["user_id"]}, {"_id": 0})
    user_plain = decrypt_user_for_api(user)
    token = create_jwt_token(
        user["id"],
        user_plain.get("phone") or user_plain.get("email"),
        user.get("is_admin", False),
    )
    
    return TokenResponse(
        access_token=token,
        user=UserResponse(**{k: v for k, v in user_plain.items() if k != "pin_hash"}),
    )


@router.post("/set-pin")
async def set_pin(request: PINSetup, current_user: dict = Depends(get_current_user)):
    """Set or update PIN for logged in user"""
    if len(request.pin) < 4 or len(request.pin) > 6:
        raise HTTPException(status_code=400, detail="PIN must be 4-6 digits")
    
    if not request.pin.isdigit():
        raise HTTPException(status_code=400, detail="PIN must contain only numbers")
    
    await db.users.update_one(
        {"id": current_user["id"]},
        {"$set": {"pin_hash": hash_pin(request.pin)}}
    )
    
    return {"success": True, "message": "PIN updated successfully"}


@router.get("/me", response_model=UserResponse)
async def get_me(current_user: dict = Depends(get_current_user)):
    """Get current user info"""
    return UserResponse(**decrypt_user_for_api(current_user))


@router.put("/profile")
async def update_profile(
    full_name: str = None,
    email: str = None,
    current_user: dict = Depends(get_current_user)
):
    """Update user profile"""
    from utils.sanitize import sanitize_email, sanitize_name

    update_data = {}
    if full_name:
        update_data["full_name"] = sanitize_name(full_name)
    if email:
        update_data["email"] = sanitize_email(email)
    
    if update_data:
        encrypted = prepare_user_for_storage(update_data)
        await db.users.update_one({"id": current_user["id"]}, {"$set": encrypted})
    
    updated_user = await db.users.find_one({"id": current_user["id"]}, {"_id": 0})
    updated_plain = decrypt_user_for_api(updated_user)
    return UserResponse(**{k: v for k, v in updated_plain.items() if k != "pin_hash"})
