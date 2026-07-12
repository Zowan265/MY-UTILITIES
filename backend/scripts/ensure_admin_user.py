#!/usr/bin/env python3
"""Check or recreate the production admin account (0984664723).

Twilio SMS is not required for login — users authenticate with phone/email + PIN.

Usage:
    cd backend && python scripts/ensure_admin_user.py          # check only
    cd backend && python scripts/ensure_admin_user.py --recreate

Recreate requires ALLOW_PRODUCTION_ADMIN_SEED=1 when ENV=production.
Optional: ADMIN_SEED_PIN=123456 to set a known PIN (otherwise one is generated).
"""
import argparse
import asyncio
import os
import secrets
import sys
import uuid
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from routes.auth import normalize_identifier
from utils.config import IS_PRODUCTION
from utils.database import db
from utils.pin import hash_pin
from utils.user_crypto import decrypt_user_for_api, find_user_by_identifier, prepare_user_for_storage

ADMIN_LOCAL_PHONE = "0984664723"
ADMIN_EMAIL = "info.utilities.mw@gmail.com"
ADMIN_FULL_NAME = "Bilal Luwemba"
ADMIN_USER_ID = "admin-bilal-001"


def _random_pin() -> str:
    return "".join(secrets.choice("0123456789") for _ in range(6))


async def _load_admin() -> dict | None:
    _, normalized_phone = normalize_identifier(ADMIN_LOCAL_PHONE)
    user = await find_user_by_identifier("phone", normalized_phone)
    if user:
        return user
    return await find_user_by_identifier("email", ADMIN_EMAIL)


async def check_admin() -> int:
    user = await _load_admin()
    if not user:
        print(f"NOT FOUND: no admin for {ADMIN_LOCAL_PHONE} or {ADMIN_EMAIL}")
        print("Run with --recreate to create the account (requires ALLOW_PRODUCTION_ADMIN_SEED=1 in production).")
        return 1

    plain = decrypt_user_for_api(user) or {}
    print("Admin account found:")
    print(f"  id:        {user.get('id')}")
    print(f"  name:      {plain.get('full_name')}")
    print(f"  phone:     {plain.get('phone') or '(none)'}")
    print(f"  email:     {plain.get('email') or '(none)'}")
    print(f"  is_admin:  {user.get('is_admin', False)}")
    print(f"  verified:  {user.get('is_verified', False)}")
    print(f"  has_pin:   {bool(user.get('pin_hash'))}")

    issues = []
    if not user.get("is_admin"):
        issues.append("is_admin is False")
    if not user.get("pin_hash"):
        issues.append("no PIN set")
    if not plain.get("phone"):
        issues.append("phone missing — login with 0984664723 will fail")

    if issues:
        print("\nIssues:")
        for item in issues:
            print(f"  - {item}")
        print("\nRecommend: python scripts/ensure_admin_user.py --recreate")
        return 2

    print("\nAdmin account looks healthy. Login with phone + PIN should work.")
    return 0


async def recreate_admin() -> int:
    if IS_PRODUCTION and os.environ.get("ALLOW_PRODUCTION_ADMIN_SEED") != "1":
        print(
            "Refusing to recreate admin in production without ALLOW_PRODUCTION_ADMIN_SEED=1",
            file=sys.stderr,
        )
        return 1

    _, normalized_phone = normalize_identifier(ADMIN_LOCAL_PHONE)
    pin = os.environ.get("ADMIN_SEED_PIN") or _random_pin()
    if len(pin) < 4 or len(pin) > 6 or not pin.isdigit():
        print("ADMIN_SEED_PIN must be 4-6 digits", file=sys.stderr)
        return 1

    existing = await _load_admin()
    user_id = existing["id"] if existing else ADMIN_USER_ID

    doc = prepare_user_for_storage({
        "id": user_id,
        "phone": normalized_phone,
        "email": ADMIN_EMAIL,
        "full_name": ADMIN_FULL_NAME,
        "is_admin": True,
        "is_verified": True,
        "pin_hash": hash_pin(pin),
        "created_at": (existing or {}).get("created_at") or datetime.now(timezone.utc).isoformat(),
    })

    if existing:
        await db.users.update_one({"id": user_id}, {"$set": doc})
        action = "Updated"
    else:
        if await db.users.find_one({"id": user_id}, {"_id": 0}):
            doc["id"] = str(uuid.uuid4())
            user_id = doc["id"]
        await db.users.insert_one(doc)
        action = "Created"

    print(f"{action} admin account:")
    print(f"  phone: {ADMIN_LOCAL_PHONE} ({normalized_phone})")
    print(f"  email: {ADMIN_EMAIL}")
    print(f"  name:  {ADMIN_FULL_NAME}")
    if os.environ.get("ADMIN_SEED_PIN"):
        print("  PIN:   (from ADMIN_SEED_PIN env)")
    else:
        print(f"  PIN:   {pin}  (save this — shown once)")
    return 0


async def main() -> None:
    parser = argparse.ArgumentParser(description="Check or recreate SmartPay admin user")
    parser.add_argument("--recreate", action="store_true", help="Create or repair the admin account")
    args = parser.parse_args()

    code = await recreate_admin() if args.recreate else await check_admin()
    sys.exit(code)


if __name__ == "__main__":
    asyncio.run(main())
