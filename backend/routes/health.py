"""
Health and status routes
"""
from datetime import datetime, timezone
from fastapi import APIRouter

from utils.config import integration_status, IS_PRODUCTION, SITE_DOMAIN
from utils.amount_limits import platform_limits

router = APIRouter(tags=["Health"])


@router.get("/")
async def root():
    return {"message": "My Utilities API", "version": "2.0.0", "site": SITE_DOMAIN}


@router.get("/limits")
async def payment_limits():
    """Platform-wide payment amount limits for client-side validation."""
    return platform_limits()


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
