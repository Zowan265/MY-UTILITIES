"""
Health and status routes
"""
import time
from datetime import datetime, timezone
from fastapi import APIRouter

from utils.config import integration_status, IS_PRODUCTION, SITE_DOMAIN
from utils.amount_limits import platform_limits
from utils.database import db

router = APIRouter(tags=["Health"])

_USER_COUNT_CACHE_SECONDS = 60
_user_count_cache = {"users": None, "at": 0.0}


@router.get("/")
async def root():
    return {"message": "My Utilities API", "version": "2.0.0", "site": SITE_DOMAIN}


@router.get("/limits")
async def payment_limits():
    """Platform-wide payment amount limits for client-side validation."""
    return platform_limits()


@router.get("/public/stats")
async def public_stats():
    """Registered user count for the public marketing pages. No personal data."""
    now = time.monotonic()
    cached = _user_count_cache["users"]
    if cached is not None and now - _user_count_cache["at"] < _USER_COUNT_CACHE_SECONDS:
        return {"users": cached}

    total_users = await db.users.count_documents({})
    _user_count_cache["users"] = total_users
    _user_count_cache["at"] = now
    return {"users": total_users}


@router.get("/health")
async def health_check():
    integrations = integration_status()
    return {
        "status": "healthy",
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "environment": "production" if IS_PRODUCTION else "development",
        "site": SITE_DOMAIN,
        "integrations": integrations,
        "ready_for_payments": integrations["paychangu"] or integrations["demo_mode"],
        "ready_for_otp_email": integrations["email"] or not IS_PRODUCTION,
        "ready_for_whatsapp": integrations.get("whatsapp", False),
    }
