"""
Database connection singleton
"""
from __future__ import annotations

from .config import DB_BACKEND, MONGO_URL, DB_NAME, SUPABASE_DB_CONNECTION_STRING

if DB_BACKEND == "supabase":
    from .supabase_document_store import MongoLikeDB, SupabaseDocumentStore

    _store = SupabaseDocumentStore(SUPABASE_DB_CONNECTION_STRING or "")
    db = MongoLikeDB(_store)
    client = None
else:
    # Legacy MongoDB backend (dev / fallback)
    from motor.motor_asyncio import AsyncIOMotorClient

    _client = AsyncIOMotorClient(MONGO_URL)
    db = _client[DB_NAME]
    client = _client
