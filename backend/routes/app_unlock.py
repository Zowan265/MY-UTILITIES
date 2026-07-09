"""
Application master passphrase unlock (protects API before user login).
"""
from fastapi import APIRouter, HTTPException, Request
from pydantic import BaseModel, Field

from utils.app_guard import (
    APP_UNLOCK_EXPIRATION_MINUTES,
    APP_UNLOCK_HEADER,
    create_app_unlock_token,
    verify_app_unlock_token,
    verify_master_passphrase,
)
from utils.config import APP_GUARD_ENABLED
from utils.rate_limit import (
    assert_not_locked,
    clear_failures,
    client_ip,
    enforce_ip_rate,
    register_failure,
)

router = APIRouter(prefix="/app", tags=["App Security"])


class AppUnlockRequest(BaseModel):
    passphrase: str = Field(..., min_length=8, description="32-word master passphrase (spaces allowed)")


class AppUnlockResponse(BaseModel):
    success: bool
    unlock_token: str
    expires_in_minutes: int
    message: str


@router.get("/status")
async def app_guard_status(request: Request):
    token = request.headers.get(APP_UNLOCK_HEADER)
    admin_unlocked = (
        not APP_GUARD_ENABLED or verify_app_unlock_token(token)
    )
    return {
        "guard_enabled": APP_GUARD_ENABLED,
        "requires_unlock": APP_GUARD_ENABLED,
        "admin_unlocked": admin_unlocked,
        "scope": "admin_only",
    }


@router.post("/unlock", response_model=AppUnlockResponse)
async def unlock_app(request: AppUnlockRequest, http_request: Request):
    if not APP_GUARD_ENABLED:
        return AppUnlockResponse(
            success=True,
            unlock_token=create_app_unlock_token(),
            expires_in_minutes=APP_UNLOCK_EXPIRATION_MINUTES,
            message="App guard disabled in this environment.",
        )
    enforce_ip_rate(http_request, "app-unlock", limit=10, window_seconds=300)
    lock_key = f"app-unlock:{client_ip(http_request)}"
    assert_not_locked(lock_key)
    if not verify_master_passphrase(request.passphrase):
        register_failure(lock_key)
        raise HTTPException(status_code=401, detail="Invalid master security passphrase")
    clear_failures(lock_key)
    return AppUnlockResponse(
        success=True,
        unlock_token=create_app_unlock_token(),
        expires_in_minutes=APP_UNLOCK_EXPIRATION_MINUTES,
        message="Application unlocked.",
    )
