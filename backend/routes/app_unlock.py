"""
Application master passphrase unlock (protects API before user login).
"""
from fastapi import APIRouter, HTTPException
from pydantic import BaseModel, Field

from utils.app_guard import (
    APP_UNLOCK_EXPIRATION_MINUTES,
    create_app_unlock_token,
    verify_master_passphrase,
)
from utils.config import APP_GUARD_ENABLED

router = APIRouter(prefix="/app", tags=["App Security"])


class AppUnlockRequest(BaseModel):
    passphrase: str = Field(..., min_length=8, description="32-word master passphrase (spaces allowed)")


class AppUnlockResponse(BaseModel):
    success: bool
    unlock_token: str
    expires_in_minutes: int
    message: str


@router.get("/status")
async def app_guard_status():
    return {
        "guard_enabled": APP_GUARD_ENABLED,
        "requires_unlock": APP_GUARD_ENABLED,
        "scope": "admin_only",
    }


@router.post("/unlock", response_model=AppUnlockResponse)
async def unlock_app(request: AppUnlockRequest):
    if not APP_GUARD_ENABLED:
        return AppUnlockResponse(
            success=True,
            unlock_token=create_app_unlock_token(),
            expires_in_minutes=APP_UNLOCK_EXPIRATION_MINUTES,
            message="App guard disabled in this environment.",
        )
    if not verify_master_passphrase(request.passphrase):
        raise HTTPException(status_code=401, detail="Invalid master security passphrase")
    return AppUnlockResponse(
        success=True,
        unlock_token=create_app_unlock_token(),
        expires_in_minutes=APP_UNLOCK_EXPIRATION_MINUTES,
        message="Application unlocked.",
    )
