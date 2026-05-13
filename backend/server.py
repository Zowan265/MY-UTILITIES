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

# Load environment variables
ROOT_DIR = Path(__file__).parent
load_dotenv(ROOT_DIR / '.env')

# Logging
logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(name)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)

# Create the main app
app = FastAPI(
    title="My Utilities API",
    version="2.0.0",
    description="Multi-language fintech application for utility payments in Malawi"
)

# CORS Configuration
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# ============== IMPORT AND REGISTER ALL ROUTES ==============

# Core Auth & User Routes
from routes.auth import router as auth_router
from routes.admin import router as admin_router

# Transaction & Payment Routes  
from routes.transactions import router as transactions_router
from routes.providers import router as providers_router

# Utility Management Routes
from routes.dashboard import router as dashboard_router
from routes.monitoring import router as monitoring_router
from routes.notifications import router as notifications_router

# Organization & Groups
from routes.organizations import router as organizations_router
from routes.groups import router as groups_router

# New Feature Routes (Wallet, Rewards, etc.)
from routes.wallet import router as wallet_router
from routes.rewards import router as rewards_router
from routes.scheduling import router as scheduling_router
from routes.qr_codes import router as qr_router
from routes.split_bills import router as split_bills_router
from routes.insights import router as insights_router
from routes.security import router as security_router
from routes.automation import router as automation_router

# System Routes
from routes.health import router as health_router
from routes.flutter import router as flutter_router

# ============== REGISTER ROUTERS WITH /api PREFIX ==============

# Auth Routes
app.include_router(auth_router, prefix="/api")
app.include_router(admin_router, prefix="/api")

# Transaction Routes
app.include_router(transactions_router, prefix="/api")
app.include_router(providers_router, prefix="/api")

# Utility Routes
app.include_router(dashboard_router, prefix="/api")
app.include_router(monitoring_router, prefix="/api")
app.include_router(notifications_router, prefix="/api")

# Organization & Groups
app.include_router(organizations_router, prefix="/api")
app.include_router(groups_router, prefix="/api")

# New Feature Routes
app.include_router(wallet_router, prefix="/api")
app.include_router(rewards_router, prefix="/api")
app.include_router(scheduling_router, prefix="/api")
app.include_router(qr_router, prefix="/api")
app.include_router(split_bills_router, prefix="/api")
app.include_router(insights_router, prefix="/api")
app.include_router(security_router, prefix="/api")
app.include_router(automation_router, prefix="/api")

# System Routes
app.include_router(health_router, prefix="/api")
app.include_router(flutter_router, prefix="/api")

# ============== ROOT ENDPOINT ==============

@app.get("/")
async def root():
    """Root endpoint"""
    return {
        "name": "My Utilities API",
        "version": "2.0.0",
        "status": "running",
        "docs": "/docs"
    }

# ============== STARTUP EVENT ==============

@app.on_event("startup")
async def startup_event():
    """Initialize on startup"""
    logger.info("My Utilities API starting up...")
    logger.info(f"Demo Mode: {os.environ.get('DEMO_MODE', 'false')}")
    
    # Seed default providers if needed
    from utils.database import db
    
    providers_count = await db.providers.count_documents({})
    if providers_count == 0:
        logger.info("Seeding default providers...")
        default_providers = [
            {"code": "ESCOM", "name": "ESCOM Prepaid", "type": "electricity", "account_label": "Meter Number", "min_amount": 500, "max_amount": 500000},
            {"code": "LLWB", "name": "Lilongwe Water Board", "type": "water", "account_label": "Account Number", "min_amount": 500, "max_amount": 100000},
            {"code": "BWB", "name": "Blantyre Water Board", "type": "water", "account_label": "Account Number", "min_amount": 500, "max_amount": 100000},
            {"code": "NRW", "name": "Northern Region Water Board", "type": "water", "account_label": "Account Number", "min_amount": 500, "max_amount": 100000},
            {"code": "DSTV", "name": "DStv", "type": "tv", "account_label": "Smart Card Number", "min_amount": 1000, "max_amount": 50000},
            {"code": "GOTV", "name": "GOtv", "type": "tv", "account_label": "IUC Number", "min_amount": 500, "max_amount": 20000},
            {"code": "STARTIMES", "name": "StarTimes", "type": "tv", "account_label": "Smart Card Number", "min_amount": 500, "max_amount": 20000},
        ]
        await db.providers.insert_many(default_providers)
        logger.info(f"Seeded {len(default_providers)} providers")
    
    logger.info("My Utilities API ready!")

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8001)
