#!/usr/bin/env python3
"""Seed (or update) the main admin account with full admin capabilities.

Usage:
    cd backend && python scripts/seed_main_admin.py

Credentials created:
    Phone: 0994123079  (stored normalized as +265994123079)
    Email: info.utilities.mw@gmail.com
    PIN:   7569
    is_admin: True (grants all admin capabilities)
"""
import asyncio
import sys
import uuid
from datetime import datetime, timezone
from pathlib import Path

# Allow: cd backend && python scripts/seed_main_admin.py
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from motor.motor_asyncio import AsyncIOMotorClient

from utils.config import MONGO_URL, DB_NAME
from utils.pin import hash_pin
from utils.user_crypto import prepare_user_for_storage
from utils.field_encryption import lookup_hash

RAW_PHONE = "0994123079"
NORMALIZED_PHONE = "+265" + RAW_PHONE.lstrip("0")  # +265994123079
EMAIL = "info.utilities.mw@gmail.com"
PIN = "7569"
FULL_NAME = "Utilities MW Admin"


async def main() -> None:
    client = AsyncIOMotorClient(MONGO_URL)
    db = client[DB_NAME]
    now = datetime.now(timezone.utc).isoformat()

    phone_key = lookup_hash(NORMALIZED_PHONE)
    existing = await db.users.find_one({"phone_lookup": phone_key}, {"_id": 0, "id": 1})

    user_id = existing["id"] if existing else str(uuid.uuid4())

    doc = prepare_user_for_storage({
        "id": user_id,
        "email": EMAIL,
        "phone": NORMALIZED_PHONE,
        "full_name": FULL_NAME,
        "is_admin": True,
        "is_verified": True,
        "pin_hash": hash_pin(PIN),
        "created_at": existing.get("created_at", now) if existing else now,
        "updated_at": now,
    })

    await db.users.update_one(
        {"phone_lookup": phone_key},
        {"$set": doc},
        upsert=True,
    )

    action = "Updated" if existing else "Created"
    print(f"{action} main admin: {FULL_NAME}")
    print(f"  Login phone : {RAW_PHONE}  (normalized {NORMALIZED_PHONE})")
    print(f"  Login email : {EMAIL}")
    print(f"  PIN         : {PIN}")
    print("  is_admin    : True (all admin capabilities)")

    client.close()


if __name__ == "__main__":
    asyncio.run(main())
