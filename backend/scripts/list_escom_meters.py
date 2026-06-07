#!/usr/bin/env python3
"""List ESCOM meters from recent successful transactions (plain account numbers)."""
import asyncio
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from dotenv import load_dotenv
load_dotenv(ROOT / ".env")

from utils.database import db
from utils.field_encryption import decrypt_value


async def main():
    txs = await db.transactions.find(
        {"provider_code": "ESCOM", "status": "success"},
        {"_id": 0, "account_number": 1, "amount": 1, "token_units": 1},
    ).sort("created_at", -1).limit(10).to_list(10)

    seen = set()
    for tx in txs:
        plain = decrypt_value(tx.get("account_number", ""))
        if plain and plain not in seen:
            seen.add(plain)
            print(plain, f"amount={tx.get('amount')}", f"units={tx.get('token_units')}")

    if not seen:
        print("No ESCOM transactions found in DB")


if __name__ == "__main__":
    asyncio.run(main())
