"""
My Utilities API - Modular Server
FastAPI application with organized route modules
"""
from fastapi import FastAPI
from starlette.middleware.cors import CORSMiddleware
from pathlib import Path
from dotenv import load_dotenv
import logging
import os

ROOT_DIR = Path(__file__).parent
load_dotenv(ROOT_DIR / '.env')

from utils.config import (
    CORS_ORIGINS,
    DEMO_MODE,
    ENABLE_API_DOCS,
    ENABLE_FLUTTER_FILE_SERVE,
    FRONTEND_URL,
    IS_PRODUCTION,
    integration_status,
    log_integration_warnings,
    validate_production_config,
)

validate_production_config()

logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(name)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)

app = FastAPI(
    title="My Utilities API",
    version="2.0.0",
    description="Multi-language fintech application for utility payments in Malawi",
    docs_url="/docs" if ENABLE_API_DOCS else None,
    redoc_url="/redoc" if ENABLE_API_DOCS else None,
    openapi_url="/openapi.json" if ENABLE_API_DOCS else None,
)

if CORS_ORIGINS == ["*"]:
    app.add_middleware(
        CORSMiddleware,
        allow_origins=["*"],
        allow_credentials=False,
        allow_methods=["*"],
        allow_headers=["*"],
    )
elif not IS_PRODUCTION:
    # Dev/preview: allow any local port (npm start, serve on 3000, 58215, LAN IP, etc.)
    app.add_middleware(
        CORSMiddleware,
        allow_origin_regex=r"https?://(localhost|127\.0\.0\.1|\[::1\]|192\.168\.\d+\.\d+|172\.\d+\.\d+\.\d+)(:\d+)?",
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )
else:
    app.add_middleware(
        CORSMiddleware,
        allow_origins=CORS_ORIGINS,
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )

from routes.auth import router as auth_router
from routes.admin import router as admin_router
from routes.transactions import router as transactions_router
from routes.providers import router as providers_router
from routes.dashboard import router as dashboard_router
from routes.monitoring import router as monitoring_router
from routes.notifications import router as notifications_router
from routes.organizations import router as organizations_router
from routes.groups import router as groups_router
from routes.wallet import router as wallet_router
from routes.scheduling import router as scheduling_router
from routes.qr_codes import router as qr_router
from routes.split_bills import router as split_bills_router
from routes.insights import router as insights_router
from routes.security import router as security_router
from routes.beneficiaries import router as beneficiaries_router
from routes.automation import router as automation_router
from routes.rewards import router as rewards_router
from routes.health import router as health_router
from routes.paychangu import router as paychangu_router
from routes.app_unlock import router as app_unlock_router
from routes.whatsapp import router as whatsapp_router
from middleware.app_guard_middleware import AppGuardMiddleware

app.add_middleware(AppGuardMiddleware)

app.include_router(app_unlock_router, prefix="/api")
app.include_router(auth_router, prefix="/api")
app.include_router(admin_router, prefix="/api")
app.include_router(transactions_router, prefix="/api")
app.include_router(providers_router, prefix="/api")
app.include_router(dashboard_router, prefix="/api")
app.include_router(monitoring_router, prefix="/api")
app.include_router(notifications_router, prefix="/api")
app.include_router(organizations_router, prefix="/api")
app.include_router(groups_router, prefix="/api")
app.include_router(wallet_router, prefix="/api")
app.include_router(scheduling_router, prefix="/api")
app.include_router(qr_router, prefix="/api")
app.include_router(split_bills_router, prefix="/api")
app.include_router(insights_router, prefix="/api")
app.include_router(security_router, prefix="/api")
app.include_router(beneficiaries_router, prefix="/api")
app.include_router(automation_router, prefix="/api")
app.include_router(rewards_router, prefix="/api")
app.include_router(health_router, prefix="/api")
app.include_router(paychangu_router, prefix="/api")
app.include_router(whatsapp_router, prefix="/api")

if ENABLE_FLUTTER_FILE_SERVE:
    from routes.flutter import router as flutter_router
    app.include_router(flutter_router, prefix="/api")
    logger.warning("Flutter file serving is ENABLED — disable in production (ENABLE_FLUTTER_FILE_SERVE=false)")


@app.get("/")
async def root():
    """Root endpoint"""
    payload = {
        "name": "My Utilities API",
        "version": "2.0.0",
        "status": "running",
        "environment": "production" if IS_PRODUCTION else "development",
    }
    if ENABLE_API_DOCS:
        payload["docs"] = "/docs"
    return payload


@app.on_event("startup")
async def startup_event():
    """Initialize on startup"""
    logger.info("My Utilities API starting up...")
    logger.info(f"Environment: {'production' if IS_PRODUCTION else 'development'}")
    logger.info(f"Demo Mode: {DEMO_MODE}")
    logger.info(f"Frontend URL: {FRONTEND_URL}")
    logger.info(f"Integrations: {integration_status()}")
    log_integration_warnings(logger)

    from utils.database import db

    providers_count = await db.providers.count_documents({})
    if providers_count == 0:
        logger.info("Seeding default providers...")
        default_providers = [
            {"code": "ESCOM", "name": "ESCOM Prepaid", "type": "electricity", "billing_mode": "prepaid", "account_label": "Meter Number", "min_amount": 500, "max_amount": 500000, "is_active": True},
            {"code": "ESCOM_POSTPAID", "name": "ESCOM Postpaid", "type": "electricity", "billing_mode": "postpaid", "account_label": "Account Number", "min_amount": 500, "max_amount": 500000, "is_active": True},
            {"code": "LWB", "name": "Lilongwe Water Board (Postpaid)", "type": "water", "billing_mode": "postpaid", "account_label": "Account Number", "min_amount": 500, "max_amount": 100000, "is_active": True},
            {"code": "LWB_PREPAID", "name": "Lilongwe Water Board (Prepaid)", "type": "water", "billing_mode": "prepaid", "account_label": "Meter Number", "min_amount": 500, "max_amount": 100000, "is_active": True},
            {"code": "BWB", "name": "Blantyre Water Board (Postpaid)", "type": "water", "billing_mode": "postpaid", "account_label": "Account Number", "min_amount": 500, "max_amount": 100000, "is_active": True},
            {"code": "BWB_PREPAID", "name": "Blantyre Water Board (Prepaid)", "type": "water", "billing_mode": "prepaid", "account_label": "Meter Number", "min_amount": 500, "max_amount": 100000, "is_active": True},
            {"code": "NRWB", "name": "Northern Region Water Board (Postpaid)", "type": "water", "billing_mode": "postpaid", "account_label": "Account Number", "min_amount": 500, "max_amount": 100000, "is_active": True},
            {"code": "NRWB_PREPAID", "name": "Northern Region Water Board (Prepaid)", "type": "water", "billing_mode": "prepaid", "account_label": "Meter Number", "min_amount": 500, "max_amount": 100000, "is_active": True},
            {"code": "DSTV", "name": "DStv", "type": "tv", "account_label": "Smart Card Number", "min_amount": 1000, "max_amount": 50000, "is_active": True},
            {"code": "GOTV", "name": "GOtv", "type": "tv", "account_label": "IUC Number", "min_amount": 500, "max_amount": 20000, "is_active": True},
            {"code": "STARTIMES", "name": "StarTimes", "type": "tv", "account_label": "Smart Card Number", "min_amount": 500, "max_amount": 20000, "is_active": True},
            {"code": "MRA", "name": "Malawi Revenue Authority", "type": "tax", "account_label": "PRN or TPIN", "min_amount": 0, "max_amount": 10000000, "is_active": True},
        ]
        await db.providers.insert_many(default_providers)
        logger.info(f"Seeded {len(default_providers)} providers")

    # Ensure MRA is available for tax payments (including bank transfer).
    # Users can pay a duty bill using either the per-bill Payment Registration
    # Number (PRN) or their standing Taxpayer Identification Number (TPIN).
    await db.providers.update_one(
        {"code": "MRA"},
        {"$set": {
            "name": "Malawi Revenue Authority",
            "type": "tax",
            "account_label": "PRN or TPIN",
            "min_amount": 0,
            "max_amount": 10000000,
            "is_active": True,
        }},
        upsert=True,
    )

    # Upsert prepaid/postpaid utility billers (existing DBs already have seed data).
    utility_billers = [
        {"code": "ESCOM", "name": "ESCOM Prepaid", "type": "electricity", "billing_mode": "prepaid", "account_label": "Meter Number", "min_amount": 500, "max_amount": 500000},
        {"code": "ESCOM_POSTPAID", "name": "ESCOM Postpaid", "type": "electricity", "billing_mode": "postpaid", "account_label": "Account Number", "min_amount": 500, "max_amount": 500000},
        {"code": "LWB", "name": "Lilongwe Water Board (Postpaid)", "type": "water", "billing_mode": "postpaid", "account_label": "Account Number", "min_amount": 500, "max_amount": 100000},
        {"code": "LWB_PREPAID", "name": "Lilongwe Water Board (Prepaid)", "type": "water", "billing_mode": "prepaid", "account_label": "Meter Number", "min_amount": 500, "max_amount": 100000},
        {"code": "BWB", "name": "Blantyre Water Board (Postpaid)", "type": "water", "billing_mode": "postpaid", "account_label": "Account Number", "min_amount": 500, "max_amount": 100000},
        {"code": "BWB_PREPAID", "name": "Blantyre Water Board (Prepaid)", "type": "water", "billing_mode": "prepaid", "account_label": "Meter Number", "min_amount": 500, "max_amount": 100000},
        {"code": "NRWB", "name": "Northern Region Water Board (Postpaid)", "type": "water", "billing_mode": "postpaid", "account_label": "Account Number", "min_amount": 500, "max_amount": 100000},
        {"code": "NRWB_PREPAID", "name": "Northern Region Water Board (Prepaid)", "type": "water", "billing_mode": "prepaid", "account_label": "Meter Number", "min_amount": 500, "max_amount": 100000},
    ]
    for provider in utility_billers:
        await db.providers.update_one(
            {"code": provider["code"]},
            {"$set": {**provider, "is_active": True}},
            upsert=True,
        )

    await db.providers.update_many({"is_active": {"$exists": False}}, {"$set": {"is_active": True}})
    for old_code, new_code in [("LLWB", "LWB"), ("NRW", "NRWB")]:
        await db.providers.update_one({"code": old_code}, {"$set": {"code": new_code, "is_active": True}})

    logger.info("My Utilities API ready!")


if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8001)
