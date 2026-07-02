#!/usr/bin/env bash
# One-shot Supabase setup (schema + env bootstrap + verify)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "==> 1/3 Bootstrap .env (security credentials)"
python3 scripts/bootstrap_env.py

echo ""
echo "==> 2/3 Install Python deps for Supabase setup"
python3 -m pip install -q asyncpg python-dotenv bcrypt 2>/dev/null || pip3 install -q asyncpg python-dotenv bcrypt

echo ""
echo "==> 3/3 Apply Supabase schema + verify connection"
python3 scripts/setup_supabase.py

echo ""
echo "Done. Next: ./scripts/deploy-utilities-mw.sh (on your Hostinger VPS)"
