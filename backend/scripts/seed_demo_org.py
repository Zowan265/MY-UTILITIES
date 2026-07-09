#!/usr/bin/env python3
"""Seed demo organization (corporate) and sample notifications for local dev."""
import asyncio
import sys
import uuid
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from motor.motor_asyncio import AsyncIOMotorClient

from utils.config import MONGO_URL, DB_NAME

DEMO_USER_ID = "demo-user-001"
DEMO_ORG_ID = "demo-org-lilongwe-coop-001"

DEMO_ORG = {
    "id": DEMO_ORG_ID,
    "name": "Lilongwe Housing Cooperative",
    "registration_number": "MW-COOP-2024-001",
    "tax_id": "TIN-99887766",
    "address": "Area 47, Plot 12",
    "city": "Lilongwe",
    "contact_person": "John Doe",
    "contact_phone": "+265888123456",
    "contact_email": "john@example.com",
    "bank_name": "National Bank of Malawi",
    "bank_account": "1002345678901",
    "credit_limit": 500000.0,
    "current_balance": 0,
    "status": "approved",
    "approved_by": "demo-admin-001",
    "approved_at": datetime.now(timezone.utc).isoformat(),
    "created_by": DEMO_USER_ID,  # John Doe; admins also see all orgs on /organizations/my
    "created_at": datetime.now(timezone.utc).isoformat(),
}

DEMO_METERS = [
    {
        "id": "demo-org-meter-001",
        "organization_id": DEMO_ORG_ID,
        "meter_number": "12345678901",
        "provider_code": "ESCOM",
        "meter_type": "electricity",
        "location_name": "Block A — Unit 1",
        "address": "Area 47, Lilongwe",
        "is_active": True,
        "created_at": datetime.now(timezone.utc).isoformat(),
    },
    {
        "id": "demo-org-meter-002",
        "organization_id": DEMO_ORG_ID,
        "meter_number": "98765432109",
        "provider_code": "LWUA",
        "meter_type": "water",
        "location_name": "Block A — Unit 2",
        "address": "Area 47, Lilongwe",
        "is_active": True,
        "created_at": datetime.now(timezone.utc).isoformat(),
    },
]

DEMO_NOTIFICATIONS = [
    {
        "id": str(uuid.uuid4()),
        "user_id": DEMO_USER_ID,
        "title": "Payment successful",
        "message": "Your ESCOM token purchase of MWK 5,000 was completed.",
        "type": "payment_success",
        "data": {},
        "is_read": False,
        "created_at": datetime.now(timezone.utc).isoformat(),
    },
    {
        "id": str(uuid.uuid4()),
        "user_id": DEMO_USER_ID,
        "title": "Organization approved",
        "message": "Lilongwe Housing Cooperative is approved for corporate cheque payments.",
        "type": "info",
        "data": {"organization_id": DEMO_ORG_ID},
        "is_read": False,
        "created_at": datetime.now(timezone.utc).isoformat(),
    },
    {
        "id": str(uuid.uuid4()),
        "user_id": DEMO_USER_ID,
        "title": "Cheque request received",
        "message": "Your bulk cheque payment request CHQ-20240519 is pending review.",
        "type": "info",
        "data": {"organization_id": DEMO_ORG_ID},
        "is_read": True,
        "created_at": datetime.now(timezone.utc).isoformat(),
    },
]


async def main() -> None:
    client = AsyncIOMotorClient(MONGO_URL)
    db = client[DB_NAME]

    await db.organizations.update_one(
        {"id": DEMO_ORG_ID},
        {"$set": DEMO_ORG},
        upsert=True,
    )
    print(f"Seeded organization: {DEMO_ORG['name']} (approved)")

    for meter in DEMO_METERS:
        await db.organization_meters.update_one(
            {"id": meter["id"]},
            {"$set": meter},
            upsert=True,
        )
    print(f"Seeded {len(DEMO_METERS)} organization meters")

    for note in DEMO_NOTIFICATIONS:
        await db.notifications.update_one(
            {"id": note["id"]},
            {"$set": note},
            upsert=True,
        )
    print(f"Seeded {len(DEMO_NOTIFICATIONS)} notifications for demo user")

    client.close()
    print("Done. Log in as the demo user (see seed_demo_users.py) → Corporate tab")


if __name__ == "__main__":
    asyncio.run(main())
