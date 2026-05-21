"""
Admin-only master passphrase gate (32-word passphrase) for /api/admin/* routes.
Customers use normal PIN login; field encryption runs server-side without user input.
"""
import hashlib
from datetime import datetime, timezone, timedelta
from typing import Optional

import bcrypt
from fastapi import HTTPException, Request
from jose import jwt, JWTError

from .config import (
    APP_GUARD_ENABLED,
    APP_MASTER_PASSWORD_HASH,
    APP_UNLOCK_EXPIRATION_MINUTES,
    JWT_ALGORITHM,
    JWT_SECRET,
)

APP_UNLOCK_CLAIM = "app_unlock"
APP_UNLOCK_HEADER = "X-App-Unlock-Token"
ADMIN_API_PREFIX = "/api/admin/"


def is_admin_api_path(path: str) -> bool:
    return path.startswith(ADMIN_API_PREFIX)


def _passphrase_digest(passphrase: str) -> bytes:
    """SHA-256 of normalized passphrase (bcrypt limit is 72 bytes)."""
    normalized = " ".join(passphrase.strip().lower().split())
    return hashlib.sha256(normalized.encode("utf-8")).digest()


def verify_master_passphrase(passphrase: str) -> bool:
    if not APP_MASTER_PASSWORD_HASH:
        return False
    try:
        return bcrypt.checkpw(
            _passphrase_digest(passphrase),
            APP_MASTER_PASSWORD_HASH.encode("utf-8"),
        )
    except (ValueError, TypeError):
        return False


def hash_master_passphrase(passphrase: str) -> str:
    return bcrypt.hashpw(_passphrase_digest(passphrase), bcrypt.gensalt()).decode("utf-8")


def create_app_unlock_token() -> str:
    expire = datetime.now(timezone.utc) + timedelta(minutes=APP_UNLOCK_EXPIRATION_MINUTES)
    payload = {"type": APP_UNLOCK_CLAIM, "exp": expire}
    return jwt.encode(payload, JWT_SECRET, algorithm=JWT_ALGORITHM)


def verify_app_unlock_token(token: Optional[str]) -> bool:
    if not token:
        return False
    try:
        payload = jwt.decode(token, JWT_SECRET, algorithms=[JWT_ALGORITHM])
        return payload.get("type") == APP_UNLOCK_CLAIM
    except JWTError:
        return False


def require_app_unlock(request: Request) -> None:
    """Require unlock token only for admin API routes."""
    if not APP_GUARD_ENABLED:
        return
    if not is_admin_api_path(request.url.path):
        return
    token = request.headers.get(APP_UNLOCK_HEADER)
    if not verify_app_unlock_token(token):
        raise HTTPException(
            status_code=403,
            detail="Admin area locked. Enter the master security passphrase to access admin tools.",
        )
