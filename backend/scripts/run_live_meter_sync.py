#!/usr/bin/env python3
"""Run live meter sync for an ESCOM meter and print result."""
import asyncio
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from dotenv import load_dotenv
load_dotenv(ROOT / ".env")

from utils.database import db
from utils.field_encryption import decrypt_value
from utils.meter_monitoring import sync_live_meter_reading


async def main():
    meter = sys.argv[1] if len(sys.argv) > 1 else "37152840668"
    tx = await db.transactions.find_one(
        {"provider_code": "ESCOM", "status": "success"},
        {"_id": 0, "user_id": 1, "account_number": 1},
        sort=[("created_at", -1)],
    )
    if not tx:
        print("No ESCOM transaction in DB")
        return

    plain = decrypt_value(tx.get("account_number", ""))
    if meter != plain:
        # find owner for supplied meter
        txs = await db.transactions.find(
            {"provider_code": "ESCOM", "status": "success"},
            {"_id": 0, "user_id": 1, "account_number": 1},
        ).sort("created_at", -1).to_list(50)
        user_id = None
        for row in txs:
            if decrypt_value(row.get("account_number", "")) == meter:
                user_id = row["user_id"]
                break
        if not user_id:
            user_id = tx["user_id"]
    else:
        user_id = tx["user_id"]
        meter = plain

    print(f"Syncing meter {meter} for user {user_id}...")
    result = await sync_live_meter_reading(user_id, meter, "ESCOM", force=True)
    print(json.dumps(result, indent=2, default=str))


if __name__ == "__main__":
    asyncio.run(main())
