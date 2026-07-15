#!/usr/bin/env python3
"""Promote an already-registered account (found by phone or email) to admin.

IMPORTANT: This script only PROMOTES an existing account (flips the
unencrypted `is_admin` flag). It deliberately does NOT create new user
records, because doing so would encrypt the phone/email/name with whatever
FIELD_ENCRYPTION_KEY / LOOKUP_PEPPER are in *this* shell's environment —
if those don't match the values actually configured on the live Render
service (they commonly won't, since Render env vars are set separately
from any local .env), the new record would be silently unreadable and
un-loginable in production. Promoting only touches a boolean field, so it
is safe regardless of which environment ran it.

If the account doesn't exist yet, have the person register normally
through the app (email + PIN), optionally add their phone number under
Profile, then run this script (or use the Admin > Users panel in the app)
to promote them.

Usage:
    cd backend && python scripts/add_admin.py --identifier 0994123079
    cd backend && python scripts/add_admin.py --identifier someone@example.com

Requires ALLOW_PRODUCTION_ADMIN_SEED=1 when ENV=production, same safety
gate as ensure_admin_user.py, so this can't be run against production by
accident.
"""
import argparse
import asyncio
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from routes.auth import normalize_identifier
from utils.config import IS_PRODUCTION
from utils.database import db
from utils.user_crypto import decrypt_user_for_api, find_user_by_identifier


async def promote_to_admin(identifier: str) -> int:
    if IS_PRODUCTION and os.environ.get("ALLOW_PRODUCTION_ADMIN_SEED") != "1":
        print(
            "Refusing to modify admin accounts in production without ALLOW_PRODUCTION_ADMIN_SEED=1",
            file=sys.stderr,
        )
        return 1

    id_type, normalized = normalize_identifier(identifier)
    existing = await find_user_by_identifier(id_type, normalized)
    if not existing:
        print(f"NOT FOUND: no account registered with {identifier}")
        print("Ask them to register in the app first (email + PIN), then re-run this.")
        return 1

    plain = decrypt_user_for_api(existing) or {}
    if existing.get("is_admin"):
        print(f"Already an admin: {plain.get('full_name') or identifier}")
        return 0

    await db.users.update_one({"id": existing["id"]}, {"$set": {"is_admin": True}})
    print(f"Promoted to admin: {plain.get('full_name') or identifier} (id={existing['id']})")
    return 0


async def main() -> None:
    parser = argparse.ArgumentParser(description="Promote an existing account to admin")
    parser.add_argument("--identifier", required=True, help="Phone (e.g. 0994123079) or email of the account to promote")
    args = parser.parse_args()

    code = await promote_to_admin(args.identifier)
    sys.exit(code)


if __name__ == "__main__":
    asyncio.run(main())
