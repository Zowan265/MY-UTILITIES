#!/usr/bin/env python3
"""Wire Supabase DB connection string into repo .env files.

Usage:
  python3 scripts/wire_supabase_env.py --password YOUR_DB_PASSWORD
  SUPABASE_DB_PASSWORD=... python3 scripts/wire_supabase_env.py

Password: Supabase Dashboard → Project Settings → Database → Database password
"""
from __future__ import annotations

import argparse
import os
from pathlib import Path
from urllib.parse import quote_plus

ROOT = Path(__file__).resolve().parent.parent
PROJECT_REF = "oqalpdrkqhvwnywozaoh"
DIRECT_HOST = f"db.{PROJECT_REF}.supabase.co"
POOLER_HOST = "aws-1-eu-central-1.pooler.supabase.com"
ENV_FILES = [ROOT / ".env", ROOT / "backend" / ".env"]


def upsert(lines: list[str], key: str, value: str) -> list[str]:
    prefix = f"{key}="
    for i, line in enumerate(lines):
        if line.startswith(prefix):
            lines[i] = f"{key}={value}"
            return lines
    lines.append(f"{key}={value}")
    return lines


def build_connection_string(password: str, *, pooler: bool = True) -> str:
    encoded = quote_plus(password)
    if pooler:
        # Session pooler (port 5432) — recommended for app backends
        return (
            f"postgresql://postgres.{PROJECT_REF}:{encoded}@{POOLER_HOST}:5432/postgres"
            "?sslmode=require"
        )
    return (
        f"postgresql://postgres:{encoded}@{DIRECT_HOST}:5432/postgres"
        "?sslmode=require"
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--password", help="Supabase database password")
    parser.add_argument(
        "--direct",
        action="store_true",
        help="Use direct db.<ref>.supabase.co instead of session pooler (default: pooler)",
    )
    args = parser.parse_args()

    password = (args.password or os.environ.get("SUPABASE_DB_PASSWORD", "")).strip()
    if not password:
        raise SystemExit(
            "Missing database password.\n"
            "Run: python3 scripts/wire_supabase_env.py --password YOUR_DB_PASSWORD\n"
            "Get it from: Supabase Dashboard → Project Settings → Database"
        )

    conn = build_connection_string(password, pooler=not args.direct)

    for path in ENV_FILES:
        if not path.exists():
            raise SystemExit(f"Missing {path}")
        lines = path.read_text(encoding="utf-8").splitlines()
        lines = upsert(lines, "SUPABASE_DB_CONNECTION_STRING", conn)
        lines = upsert(lines, "DB_BACKEND", "supabase")
        path.write_text("\n".join(lines) + "\n", encoding="utf-8")
        path.chmod(0o600)
        print(f"✓ Updated {path.relative_to(ROOT)}")

    print("\nConnection string set (password not shown).")
    print("Next: python3 scripts/setup_supabase.py  # verify read/write")


if __name__ == "__main__":
    main()
