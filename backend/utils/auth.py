"""
Authentication utilities
"""
import random
import string
from datetime import datetime, timezone, timedelta
from fastapi import HTTPException, Depends
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from jose import jwt, JWTError

from .config import (
    JWT_SECRET,
    JWT_ALGORITHM,
    JWT_EXPIRATION_HOURS,
    LOGIN_LOCKOUT_MINUTES,
    LOGIN_MAX_ATTEMPTS,
)
from .database import db
from .rbac import require_admin
from .user_crypto import decrypt_user_for_api

security = HTTPBearer(auto_error=False)


def generate_otp() -> str:
    """Generate 6-digit OTP"""
    return ''.join(random.choices(string.digits, k=6))


def generate_token(token_length: int = 20) -> str:
    """Generate utility token (for electricity/water)"""
    return ''.join(random.choices(string.digits, k=token_length))


def create_jwt_token(user_id: str, phone: str, is_admin: bool = False) -> str:
    """Create JWT access token"""
    expire = datetime.now(timezone.utc) + timedelta(hours=JWT_EXPIRATION_HOURS)
    payload = {
        "sub": user_id,
        "phone": phone,
        "is_admin": is_admin,
        "exp": expire
    }
    return jwt.encode(payload, JWT_SECRET, algorithm=JWT_ALGORITHM)


async def get_current_user(credentials: HTTPAuthorizationCredentials = Depends(security)):
    """Get current authenticated user from JWT token"""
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
        return decrypt_user_for_api(user)
    except JWTError:
        raise HTTPException(status_code=401, detail="Invalid token")


async def get_admin_user(current_user: dict = Depends(get_current_user)):
    """Verify user has admin privileges"""
    return require_admin(current_user)


async def assert_not_locked(identifier: str) -> None:
    record = await db.login_attempts.find_one({"identifier": identifier}, {"_id": 0})
    if not record:
        return
    locked_until = record.get("locked_until")
    if not locked_until:
        return
    locked_dt = datetime.fromisoformat(locked_until)
    if datetime.now(timezone.utc) < locked_dt:
        remaining = int((locked_dt - datetime.now(timezone.utc)).total_seconds() // 60) + 1
        raise HTTPException(
            status_code=429,
            detail=f"Too many failed attempts. Try again in {remaining} minute(s).",
        )


async def record_failed_login(identifier: str) -> None:
    now = datetime.now(timezone.utc)
    record = await db.login_attempts.find_one({"identifier": identifier}, {"_id": 0})
    attempts = (record or {}).get("attempts", 0) + 1
    update = {
        "identifier": identifier,
        "attempts": attempts,
        "last_failed_at": now.isoformat(),
    }
    if attempts >= LOGIN_MAX_ATTEMPTS:
        update["locked_until"] = (now + timedelta(minutes=LOGIN_LOCKOUT_MINUTES)).isoformat()
    await db.login_attempts.update_one({"identifier": identifier}, {"$set": update}, upsert=True)


async def clear_login_attempts(identifier: str) -> None:
    await db.login_attempts.delete_one({"identifier": identifier})
