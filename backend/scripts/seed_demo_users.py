#!/usr/bin/env python3
"""Seed demo users for local development (MongoDB)."""
import asyncio
import sys
from datetime import datetime, timezone
from pathlib import Path

# Allow: cd backend && python scripts/seed_demo_users.py
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from motor.motor_asyncio import AsyncIOMotorClient

from utils.config import MONGO_URL, DB_NAME

# Matches test_paychangu_auth.py and static/README.md demo credentials
DEMO_USERS = [
    {
        "id": "demo-admin-001",
        "phone": "+265984664723",
        "email": "info.utilities.mw@gmail.com",
        "full_name": "Bilal Luwemba",
        "pin_hash": "$2b$12$lkIuP.B1PbC4faB4dBZiU.oPgirPbmGnlR.gJQI2jeh13Wf.QGq36",  # PIN: 7575
        "is_admin": True,
        "is_verified": True,
    },
    {
        "id": "demo-user-001",
        "phone": "+265888123456",
        "email": "john@example.com",
        "full_name": "John Doe",
        "pin_hash": "$2b$12$fj7lCw0ziiZswEDl6N7KXuzM2lFsseWgIwmi9FGq/8yKxus1L4vo.",  # PIN: 1234
        "is_admin": False,
        "is_verified": True,
    },
]


async def main() -> None:
    client = AsyncIOMotorClient(MONGO_URL)
    db = client[DB_NAME]
    now = datetime.now(timezone.utc).isoformat()

    for user in DEMO_USERS:
        key = {"phone": user["phone"]} if user.get("phone") else {"email": user["email"]}
        doc = {**user, "created_at": now}
        await db.users.update_one(key, {"$set": doc}, upsert=True)
        label = user["phone"] or user["email"]
        print(f"Seeded user: {user['full_name']} ({label})")

    client.close()
    print("Done. Demo login: 0984664723 / PIN 7575 (admin), 0888123456 / PIN 1234 (user)")


if __name__ == "__main__":
    asyncio.run(main())
