"""
Authentication Routes
"""
import uuid
import logging
from typing import Optional
from datetime import datetime, timezone, timedelta
from fastapi import APIRouter, HTTPException, Depends, Request

from models.schemas import (
    LoginRequest, RegisterRequest, OTPVerify, ForgotPINRequest,
    ResetPINRequest, PINSetup, DeleteAccountRequest, TokenResponse, UserResponse,
    OAuthGoogleRequest,
)
from utils.account_deletion import delete_user_account, get_wallet_balance
from utils.database import db
from utils.auth import get_current_user, create_jwt_token, generate_otp, record_user_session_start
from utils.config import OTP_TIMEOUT_MINUTES, ALLOW_DEV_OTP, BUSINESS_EMAIL, FRONTEND_URL
from utils.pin import hash_pin, verify_pin, needs_rehash
from utils.rate_limit import (
    assert_not_locked,
    clear_failures,
    enforce_ip_rate,
    register_failure,
)
from utils.user_crypto import (
    decrypt_user_for_api,
    find_user_by_identifier,
    prepare_user_for_storage,
    user_exists_email_or_phone,
)
from services.email_service import send_otp_email
from services.security_alerts import notify_auth_failure
from services.oauth_service import (
    find_or_create_oauth_user,
    oauth_status,
    user_api_payload,
    verify_google_id_token,
)

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/auth", tags=["Authentication"])

# Constant generic message so login/reset do not reveal whether an account exists.
_GENERIC_LOGIN_ERROR = "Invalid credentials. Please check your details and try again."
_ACCOUNT_EXISTS_LOGIN = "An account with this email or phone already exists. Please log in."
_EMAIL_REQUIRED_FOR_OTP = (
    "An email address is required to receive your verification code. "
    "SMS verification is not available yet."
)
_OTP_EMAIL_FAILED = (
    f"We couldn't send your verification email. Please try again in a few minutes "
    f"or contact {BUSINESS_EMAIL}."
)
# Precomputed hash used to spend equivalent bcrypt time when the account is
# missing, so response timing does not leak account existence.
_DUMMY_PIN_HASH = hash_pin("000000")


async def _build_token_response(user: dict) -> TokenResponse:
    """Build API token response from a stored user document."""
    await record_user_session_start(user["id"])
    api_user = user_api_payload(user)
    user_plain = decrypt_user_for_api(user)
    return TokenResponse(
        access_token=create_jwt_token(
            user["id"],
            user_plain.get("phone") or user_plain.get("email") or "",
            user.get("is_admin", False),
        ),
        user=UserResponse(**api_user),
        needs_pin_setup=api_user.get("needs_pin_setup", False),
    )


async def _find_user_for_registration_data(user_data: dict) -> dict | None:
    """Find an existing account matching pending registration user_data."""
    email = user_data.get("email")
    phone = user_data.get("phone")
    if email:
        found = await find_user_by_identifier("email", email)
        if found:
            return found
    if phone:
        return await find_user_by_identifier("phone", phone)
    return None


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
async def login(request: LoginRequest, http_request: Request):
    """Login with email/phone and PIN"""
    enforce_ip_rate(http_request, "login", limit=10, window_seconds=60)
    id_type, identifier = normalize_identifier(request.identifier)

    lock_key = f"login:{id_type}:{identifier}"
    assert_not_locked(lock_key)

    user = await find_user_by_identifier(id_type, identifier)

    # Always run a PIN verification (dummy hash when the account/PIN is missing)
    # so the response is uniform and does not leak whether an account exists.
    stored_hash = (user or {}).get("pin_hash") or _DUMMY_PIN_HASH
    pin_ok = verify_pin(request.pin, stored_hash)

    if not user or not user.get("pin_hash") or not pin_ok:
        register_failure(lock_key)
        notify_auth_failure(
            "login_failed",
            request=http_request,
            identifier=identifier,
            reason="invalid credentials",
        )
        raise HTTPException(status_code=401, detail=_GENERIC_LOGIN_ERROR)

    clear_failures(lock_key)

    if needs_rehash(user.get("pin_hash", "")):
        await db.users.update_one(
            {"id": user["id"]},
            {"$set": {"pin_hash": hash_pin(request.pin)}},
        )
        user = await db.users.find_one({"id": user["id"]}, {"_id": 0})

    return await _build_token_response(user)


@router.get("/oauth/status")
async def get_oauth_status():
    """Which social sign-in providers are configured (no secrets)."""
    return oauth_status()


@router.post("/oauth/google", response_model=TokenResponse)
async def oauth_google(request: OAuthGoogleRequest, http_request: Request):
    """Sign in or register with a Google ID token."""
    enforce_ip_rate(http_request, "oauth-google", limit=20, window_seconds=60)
    payload = verify_google_id_token(request.id_token)
    user, _created = await find_or_create_oauth_user(
        provider="google",
        subject_id=payload["sub"],
        email=payload.get("email"),
        full_name=payload.get("name") or payload.get("email", "").split("@")[0],
    )
    return await _build_token_response(user)


@router.post("/register")
async def register(request: RegisterRequest, http_request: Request):
    """Register a new user account"""
    enforce_ip_rate(http_request, "register", limit=5, window_seconds=300)
    if not request.email and not request.phone:
        raise HTTPException(status_code=400, detail="Email or phone number is required")

    if not request.email:
        raise HTTPException(status_code=400, detail=_EMAIL_REQUIRED_FOR_OTP)
    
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
    if email_taken or phone_taken:
        notify_auth_failure(
            "register_failed",
            request=http_request,
            identifier=email or phone,
            reason="account already exists",
        )
        raise HTTPException(status_code=400, detail=_ACCOUNT_EXISTS_LOGIN)
    
    otp_code = generate_otp()
    expires_at = datetime.now(timezone.utc) + timedelta(minutes=OTP_TIMEOUT_MINUTES)
    
    identifier = email
    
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
    
    email_sent = send_otp_email(email, otp_code, "registration")
    if email_sent:
        logger.info(f"OTP email sent successfully to {email}")
    elif not ALLOW_DEV_OTP:
        raise HTTPException(status_code=503, detail=_OTP_EMAIL_FAILED)

    response = {
        "success": True,
        "message": f"Verification code sent to {email}",
        "identifier": identifier,
        "expires_in_seconds": OTP_TIMEOUT_MINUTES * 60,
        "email_sent": email_sent,
    }

    if ALLOW_DEV_OTP and not email_sent:
        response["dev_otp"] = otp_code

    return response


@router.get("/otp-status/{identifier}")
async def get_otp_status(identifier: str):
    """Get OTP status and remaining time"""
    id_type, normalized = normalize_identifier(identifier)
    
    otp_record = await db.otp_codes.find_one({"identifier": normalized}, {"_id": 0})
    
    if not otp_record:
        return {"active": False, "message": "No OTP found"}
    
    expires_at = datetime.fromisoformat(otp_record["expires_at"])
    now = datetime.now(timezone.utc)
    
    if now > expires_at:
        return {"active": False, "expired": True, "message": "OTP expired"}
    
    remaining_seconds = int((expires_at - now).total_seconds())
    
    return {
        "active": True,
        "remaining_seconds": remaining_seconds,
        "expires_at": otp_record["expires_at"]
    }


@router.post("/resend-otp")
async def resend_otp(identifier: str, http_request: Request):
    """Resend OTP for registration or reset"""
    enforce_ip_rate(http_request, "resend-otp", limit=5, window_seconds=300)
    id_type, normalized = normalize_identifier(identifier)
    
    otp_record = await db.otp_codes.find_one({"identifier": normalized}, {"_id": 0})
    
    if not otp_record:
        raise HTTPException(status_code=400, detail="No pending verification found. Please start again.")
    
    new_otp = generate_otp()
    new_expires = datetime.now(timezone.utc) + timedelta(minutes=OTP_TIMEOUT_MINUTES)
    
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

    email_sent = False
    if otp_record.get("purpose") == "register":
        user_data = otp_record.get("user_data") or {}
        email = user_data.get("email")
        if email:
            email_sent = send_otp_email(email, new_otp, "registration")
            if not email_sent and not ALLOW_DEV_OTP:
                raise HTTPException(status_code=503, detail=_OTP_EMAIL_FAILED)

    result = {
        "success": True,
        "message": "New verification code sent",
        "expires_in_seconds": OTP_TIMEOUT_MINUTES * 60,
        "email_sent": email_sent,
    }
    if ALLOW_DEV_OTP:
        result["dev_otp"] = new_otp
    return result


@router.post("/verify-registration", response_model=TokenResponse)
async def verify_registration(request: OTPVerify, http_request: Request):
    """Verify OTP and complete registration"""
    enforce_ip_rate(http_request, "verify-registration", limit=10, window_seconds=300)
    id_type, identifier = normalize_identifier(request.identifier)

    lock_key = f"verify-registration:{identifier}"
    assert_not_locked(lock_key)

    otp_record = await db.otp_codes.find_one({"identifier": identifier}, {"_id": 0})
    
    if not otp_record:
        raise HTTPException(status_code=400, detail="No verification code found. Please register again.")
    
    if otp_record.get("purpose") != "register":
        raise HTTPException(status_code=400, detail="Invalid verification code")
    
    expires_at = datetime.fromisoformat(otp_record["expires_at"])
    if datetime.now(timezone.utc) > expires_at:
        raise HTTPException(status_code=400, detail="Verification code expired. Please register again.")
    
    if otp_record["code"] != request.code:
        register_failure(lock_key)
        notify_auth_failure(
            "register_failed",
            request=http_request,
            identifier=identifier,
            reason="invalid verification code",
        )
        raise HTTPException(status_code=400, detail="Invalid verification code")

    clear_failures(lock_key)
    user_data = otp_record.get("user_data", {})

    # Account may already exist if a prior verify succeeded server-side but the
    # client never received the token (e.g. email-only users when phone was required).
    existing = await _find_user_for_registration_data(user_data)
    if existing:
        await db.otp_codes.delete_one({"identifier": identifier})
        logger.info("Registration verify: existing account for %s — issuing login token", identifier)
        return await _build_token_response(existing)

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

    return await _build_token_response(user)


@router.post("/forgot-pin")
async def forgot_pin(request: ForgotPINRequest, http_request: Request):
    """Send OTP to reset PIN"""
    enforce_ip_rate(http_request, "forgot-pin", limit=5, window_seconds=300)
    id_type, identifier = normalize_identifier(request.identifier)

    # Uniform response whether or not the account exists (no user enumeration).
    generic_response = {
        "success": True,
        "message": f"If an account exists for {identifier}, a reset code has been sent.",
        "identifier": identifier,
        "expires_in_seconds": OTP_TIMEOUT_MINUTES * 60,
    }

    user = await find_user_by_identifier(id_type, identifier)
    if not user:
        return generic_response

    user_plain = decrypt_user_for_api(user)
    otp_code = generate_otp()
    expires_at = datetime.now(timezone.utc) + timedelta(minutes=OTP_TIMEOUT_MINUTES)
    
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

    if ALLOW_DEV_OTP and not email_sent:
        generic_response["dev_otp"] = otp_code

    return generic_response


@router.post("/reset-pin", response_model=TokenResponse)
async def reset_pin(request: ResetPINRequest, http_request: Request):
    """Reset PIN with OTP verification"""
    enforce_ip_rate(http_request, "reset-pin", limit=10, window_seconds=300)
    id_type, identifier = normalize_identifier(request.identifier)

    lock_key = f"reset-pin:{identifier}"
    assert_not_locked(lock_key)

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
        register_failure(lock_key)
        raise HTTPException(status_code=400, detail="Invalid reset code")

    clear_failures(lock_key)
    await db.users.update_one(
        {"id": otp_record["user_id"]},
        {"$set": {"pin_hash": hash_pin(request.new_pin)}}
    )
    
    await db.otp_codes.delete_one({"identifier": identifier})
    
    user = await db.users.find_one({"id": otp_record["user_id"]}, {"_id": 0})
    return await _build_token_response(user)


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
    return UserResponse(**user_api_payload(current_user))


@router.put("/profile")
async def update_profile(
    full_name: str = None,
    email: str = None,
    phone: str = None,
    current_user: dict = Depends(get_current_user)
):
    """Update user profile (name, email, phone). Phone can be added after email-only signup."""
    current_plain = decrypt_user_for_api(current_user) or {}
    update_data = {}

    if full_name:
        update_data["full_name"] = full_name.strip()

    if email:
        new_email = email.strip().lower()
        if new_email != (current_plain.get("email") or ""):
            taken = await find_user_by_identifier("email", new_email)
            if taken and taken["id"] != current_user["id"]:
                raise HTTPException(status_code=400, detail="Email already in use")
        update_data["email"] = new_email

    if phone:
        _, normalized_phone = normalize_identifier(phone)
        if normalized_phone != (current_plain.get("phone") or ""):
            taken = await find_user_by_identifier("phone", normalized_phone)
            if taken and taken["id"] != current_user["id"]:
                raise HTTPException(status_code=400, detail="Phone number already in use")
        update_data["phone"] = normalized_phone

    if update_data:
        encrypted = prepare_user_for_storage(update_data)
        await db.users.update_one({"id": current_user["id"]}, {"$set": encrypted})

    updated_user = await db.users.find_one({"id": current_user["id"]}, {"_id": 0})
    updated_plain = decrypt_user_for_api(updated_user)
    return UserResponse(**{k: v for k, v in updated_plain.items() if k != "pin_hash"})


@router.delete("/account")
async def delete_account(
    request: DeleteAccountRequest,
    current_user: dict = Depends(get_current_user),
):
    """
    Permanently delete the authenticated user's account and personal data.
    Required for App Store and Google Play apps that support registration.
    """
    if len(request.pin) < 4 or len(request.pin) > 6 or not request.pin.isdigit():
        raise HTTPException(status_code=400, detail="PIN must be 4-6 digits")

    if not verify_pin(request.pin, current_user.get("pin_hash", "")):
        raise HTTPException(status_code=401, detail="Incorrect PIN")

    if current_user.get("is_admin"):
        admin_count = await db.users.count_documents({"is_admin": True})
        if admin_count <= 1:
            raise HTTPException(
                status_code=400,
                detail="Cannot delete the only admin account. Contact support at "
                f"{BUSINESS_EMAIL}.",
            )

    balance = await get_wallet_balance(current_user["id"])
    if balance > 0:
        raise HTTPException(
            status_code=400,
            detail=f"Withdraw or spend your wallet balance (MWK {balance:,.0f}) before "
            f"deleting your account, or contact {BUSINESS_EMAIL} for help.",
        )

    user_id = current_user["id"]
    await delete_user_account(user_id)
    logger.info("User %s deleted their account via API", user_id)
    return {"success": True, "message": "Your account has been permanently deleted."}
