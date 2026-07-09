#!/usr/bin/env python3
"""
Apply Supabase schema + verify SmartPay Utilities can connect.

Prerequisites:
  - Supabase project already created
  - SUPABASE_DB_CONNECTION_STRING in repo-root .env (or env var / --connection-string)

Usage:
  pip install asyncpg python-dotenv
  python3 scripts/setup_supabase.py

  # Or pass connection string directly (avoid shell history if possible):
  python3 scripts/setup_supabase.py --connection-string "postgresql://..."
"""
from __future__ import annotations

import argparse
import asyncio
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SQL_FILE = ROOT / "backend" / "supabase" / "document_store.sql"


def load_env() -> None:
    try:
        from dotenv import load_dotenv
    except ImportError:
        return
    load_dotenv(ROOT / ".env")
    load_dotenv(ROOT / "backend" / ".env")


def get_connection_string(cli_value: str | None) -> str:
    if cli_value:
        return cli_value.strip()
    env_val = os.environ.get("SUPABASE_DB_CONNECTION_STRING", "").strip()
    if env_val:
        return env_val
    raise SystemExit(
        "Missing SUPABASE_DB_CONNECTION_STRING.\n"
        "Add it to .env (Supabase → Project Settings → Database → Connection string → URI)\n"
        "Or run: python3 scripts/setup_supabase.py --connection-string 'postgresql://...'"
    )


async def apply_schema(conn_string: str) -> None:
    import asyncpg

    if not SQL_FILE.exists():
        raise SystemExit(f"SQL file not found: {SQL_FILE}")

    sql = SQL_FILE.read_text(encoding="utf-8")
    # Strip comments and run as one script (asyncpg supports multiple statements)
    conn = await asyncpg.connect(conn_string, statement_cache_size=0)
    try:
        await conn.execute(sql)
        print("✓ Applied schema: public.document_store")
    finally:
        await conn.close()


async def verify(conn_string: str) -> None:
    import asyncpg

    conn = await asyncpg.connect(conn_string, statement_cache_size=0)
    try:
        exists = await conn.fetchval(
            """
            SELECT EXISTS (
              SELECT 1 FROM information_schema.tables
              WHERE table_schema = 'public' AND table_name = 'document_store'
            )
            """
        )
        if not exists:
            raise RuntimeError("document_store table not found after migration")

        count = await conn.fetchval("SELECT COUNT(*) FROM public.document_store")
        print(f"✓ Connected to Supabase Postgres (document_store rows: {count})")

        # Smoke test insert/delete
        test_id = "__setup_test__"
        await conn.execute(
            """
            INSERT INTO public.document_store (collection, doc_id, data)
            VALUES ('_setup', $1, '{"ok": true}'::jsonb)
            ON CONFLICT (collection, doc_id) DO UPDATE SET data = EXCLUDED.data
            """,
            test_id,
        )
        ok = await conn.fetchval(
            "SELECT (data->>'ok')::boolean FROM public.document_store WHERE collection = '_setup' AND doc_id = $1",
            test_id,
        )
        await conn.execute(
            "DELETE FROM public.document_store WHERE collection = '_setup' AND doc_id = $1",
            test_id,
        )
        if ok is not True:
            raise RuntimeError("JSONB read/write smoke test failed")
        print("✓ JSONB read/write smoke test passed")
    finally:
        await conn.close()


async def main_async(conn_string: str) -> None:
    # Normalize postgres:// → postgresql:// for asyncpg
    if conn_string.startswith("postgres://"):
        conn_string = "postgresql://" + conn_string[len("postgres://") :]

    print("Setting up Supabase for SmartPay Utilities...")
    await apply_schema(conn_string)
    await verify(conn_string)
    print()
    print("Next steps:")
    print("  1. Ensure .env has DB_BACKEND=supabase and SUPABASE_DB_CONNECTION_STRING")
    print("  2. Fill PayChangu + SMTP secrets in .env")
    print("  3. Deploy: ./scripts/deploy-utilities-mw.sh")
    print("  4. Verify: curl https://utilities.mw/health")


def main() -> None:
    parser = argparse.ArgumentParser(description="Apply Supabase schema and verify connection")
    parser.add_argument(
        "--connection-string",
        help="Supabase Postgres URI (overrides .env)",
        default=None,
    )
    args = parser.parse_args()
    load_env()
    conn_string = get_connection_string(args.connection_string)

    try:
        import asyncpg  # noqa: F401
    except ImportError:
        raise SystemExit("Install dependencies: pip install asyncpg python-dotenv")

    asyncio.run(main_async(conn_string))


if __name__ == "__main__":
    main()
