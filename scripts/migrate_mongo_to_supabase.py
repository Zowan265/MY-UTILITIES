#!/usr/bin/env python3
"""
One-time migration script: MongoDB → Supabase document_store(JSONB).

This is optional, but useful if you already have production data in Mongo.

Requirements:
  - MONGO_URL + DB_NAME must point to your MongoDB
  - SUPABASE_DB_CONNECTION_STRING must point to your Supabase Postgres
  - document_store table must exist (see backend/supabase/document_store.sql)

Usage:
  cp deploy/utilities.mw.env.example .env
  # Add MONGO_URL + SUPABASE_DB_CONNECTION_STRING + required secrets to .env as needed
  python scripts/migrate_mongo_to_supabase.py
"""

from __future__ import annotations

import asyncio
import os
import json
from datetime import datetime, timezone
from typing import Any

import asyncpg
from dotenv import load_dotenv
from pymongo import MongoClient
from bson import ObjectId


load_dotenv(os.path.join(os.path.dirname(__file__), "..", ".env"))

MONGO_URL = os.environ.get("MONGO_URL", "mongodb://localhost:27017")
DB_NAME = os.environ.get("DB_NAME", "myutilities")
SUPABASE_DB_CONNECTION_STRING = os.environ.get("SUPABASE_DB_CONNECTION_STRING", "").strip()

if not SUPABASE_DB_CONNECTION_STRING:
    raise SystemExit("Missing SUPABASE_DB_CONNECTION_STRING in environment")


TABLE_NAME = os.environ.get("SUPABASE_DOCUMENT_STORE_TABLE", "document_store")


def _to_jsonable(value: Any) -> Any:
    if isinstance(value, ObjectId):
        return str(value)
    if isinstance(value, datetime):
        # Ensure consistent ISO
        if value.tzinfo is None:
            value = value.replace(tzinfo=timezone.utc)
        return value.isoformat()
    if isinstance(value, dict):
        return {k: _to_jsonable(v) for k, v in value.items()}
    if isinstance(value, list):
        return [_to_jsonable(v) for v in value]
    return value


async def main() -> None:
    mongo = MongoClient(MONGO_URL)
    mongo_db = mongo[DB_NAME]

    conn = await asyncpg.connect(SUPABASE_DB_CONNECTION_STRING)

    collections = mongo_db.list_collection_names()
    print(f"Found {len(collections)} Mongo collections in {DB_NAME}: {collections}")

    total_docs = 0
    for collection in collections:
        print(f"Migrating collection: {collection}")
        cursor = mongo_db[collection].find({})
        batch: list[tuple[str, str, dict[str, Any], str | None]] = []
        batch_size = 500

        # Fetch in batches
        for doc in cursor:
            raw = dict(doc)
            mongo_id = raw.get("_id")
            raw.pop("_id", None)  # we store our own 'id' field

            doc_id = raw.get("id")
            if not doc_id:
                # Fallback to Mongo's _id if 'id' is missing
                doc_id = str(mongo_id) if mongo_id is not None else str(len(raw))
            raw = _to_jsonable(raw)
            raw["id"] = str(doc_id)

            created_at = raw.get("created_at")
            created_at = created_at if isinstance(created_at, str) else None

            batch.append((collection, str(doc_id), raw, created_at))

            total_docs += 1
            if len(batch) >= batch_size:
                await conn.executemany(
                    f"""
                    INSERT INTO public.{TABLE_NAME} (collection, doc_id, data, created_at, updated_at)
                    VALUES ($1, $2, $3::jsonb, COALESCE($4::timestamptz, NOW()), NOW())
                    ON CONFLICT (collection, doc_id)
                    DO UPDATE SET data = EXCLUDED.data, updated_at = NOW()
                    """,
                    batch,
                )
                batch.clear()

        if batch:
            await conn.executemany(
                f"""
                INSERT INTO public.{TABLE_NAME} (collection, doc_id, data, created_at, updated_at)
                VALUES ($1, $2, $3::jsonb, COALESCE($4::timestamptz, NOW()), NOW())
                ON CONFLICT (collection, doc_id)
                DO UPDATE SET data = EXCLUDED.data, updated_at = NOW()
                """,
                batch,
            )

        print(f"  Migrated collection {collection}")

    await conn.close()
    print(f"Done. Total documents processed: {total_docs}")


if __name__ == "__main__":
    asyncio.run(main())

