"""
Authentication utilities
"""
import secrets
from datetime import datetime, timezone, timedelta
from fastapi import HTTPException, Depends
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from jose import jwt, JWTError

from .config import JWT_SECRET, JWT_ALGORITHM, JWT_EXPIRATION_HOURS, SESSION_INACTIVITY_TIMEOUT_MINUTES
from .database import db
from .user_crypto import decrypt_user_for_api

security = HTTPBearer(auto_error=False)

_SESSION_EXPIRED_DETAIL = "Session expired due to inactivity. Please sign in again."


def generate_otp() -> str:
    """Generate a cryptographically secure 6-digit OTP."""
    return ''.join(secrets.choice("0123456789") for _ in range(6))


def generate_token(token_length: int = 20) -> str:
    """Generate a cryptographically secure utility token (for electricity/water)."""
    return ''.join(secrets.choice("0123456789") for _ in range(token_length))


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


def _parse_activity_timestamp(value: str) -> datetime | None:
    if not value:
        return None
    try:
        parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None
    if parsed.tzinfo is None:
        return parsed.replace(tzinfo=timezone.utc)
    return parsed.astimezone(timezone.utc)


def assert_session_active(user: dict) -> None:
    """Reject authenticated requests that exceed the inactivity window."""
    last_activity = _parse_activity_timestamp(user.get("last_activity_at") or "")
    if last_activity is None:
        return

    inactive_for = datetime.now(timezone.utc) - last_activity
    if inactive_for > timedelta(minutes=SESSION_INACTIVITY_TIMEOUT_MINUTES):
        raise HTTPException(status_code=401, detail=_SESSION_EXPIRED_DETAIL)


async def record_user_session_start(user_id: str) -> None:
    """Mark a fresh login/OAuth session as active."""
    now = datetime.now(timezone.utc).isoformat()
    await db.users.update_one({"id": user_id}, {"$set": {"last_activity_at": now}})


async def touch_user_activity(user_id: str) -> None:
    """Refresh server-side inactivity tracking for an authenticated request."""
    now = datetime.now(timezone.utc).isoformat()
    await db.users.update_one({"id": user_id}, {"$set": {"last_activity_at": now}})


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
        assert_session_active(user)
        await touch_user_activity(user_id)
        return decrypt_user_for_api(user)
    except JWTError:
        raise HTTPException(status_code=401, detail="Invalid token")


async def get_admin_user(current_user: dict = Depends(get_current_user)):
    """Verify user has admin privileges"""
    if not current_user.get("is_admin"):
        raise HTTPException(status_code=403, detail="Admin access required")
    return current_user
