#!/usr/bin/env python3
"""Seed demo users for LOCAL DEVELOPMENT ONLY.

Safety:
- Refuses to run when ENV=production.
- Embeds no PINs. Each demo account gets a freshly generated random PIN that is
  printed once to the console so it never lives in source control or the repo.

Usage:
    cd backend && python scripts/seed_demo_users.py
"""
import asyncio
import secrets
import sys
from datetime import datetime, timezone
from pathlib import Path

# Allow: cd backend && python scripts/seed_demo_users.py
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from utils.config import IS_PRODUCTION
from utils.database import db
from utils.pin import hash_pin
from utils.user_crypto import find_user_by_identifier, prepare_user_for_storage


def _random_pin() -> str:
    return "".join(secrets.choice("0123456789") for _ in range(6))


DEMO_USERS = [
    {
        "id": "demo-admin-001",
        "phone": "+265984664723",
        "email": "info.utilities.mw@gmail.com",
        "full_name": "Bilal Luwemba",
        "is_admin": True,
        "is_verified": True,
    },
    {
        "id": "demo-user-001",
        "phone": "+265888123456",
        "email": "john@example.com",
        "full_name": "Demo User",
        "is_admin": False,
        "is_verified": True,
    },
]


async def main() -> None:
    if IS_PRODUCTION:
        print("Refusing to seed demo users while ENV=production.", file=sys.stderr)
        sys.exit(1)

    now = datetime.now(timezone.utc).isoformat()
    printed = []

    for user in DEMO_USERS:
        pin = _random_pin()
        base = {
            **user,
            "pin_hash": hash_pin(pin),
            "created_at": now,
        }
        encrypted = prepare_user_for_storage(base)

        existing = None
        if user.get("phone"):
            existing = await find_user_by_identifier("phone", user["phone"])
        if not existing and user.get("email"):
            existing = await find_user_by_identifier("email", user["email"])

        if existing:
            encrypted["created_at"] = existing.get("created_at", now)
            await db.users.update_one({"id": existing["id"]}, {"$set": encrypted})
        else:
            await db.users.insert_one(encrypted)

        label = user["phone"] or user["email"]
        printed.append((user["full_name"], label, pin))
        print(f"Seeded user: {user['full_name']} ({label})")

    print("\nGenerated demo PINs (shown once — not stored anywhere else):")
    for name, label, pin in printed:
        print(f"  {name}: {label} / PIN {pin}")


if __name__ == "__main__":
    asyncio.run(main())
