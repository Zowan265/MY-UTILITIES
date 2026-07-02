#!/usr/bin/env bash
# Build and deploy My Utilities for utilities.mw
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DOMAIN="${DOMAIN:-utilities.mw}"
BASE_URL="https://${DOMAIN}"

if [[ ! -f .env ]]; then
  echo "Copy deploy/utilities.mw.env.example to .env and set secrets first."
  exit 1
fi

# shellcheck disable=SC1091
set -a && source .env && set +a

if [[ "${JWT_SECRET:-}" == "REPLACE_WITH_openssl_rand_hex_32" ]] || [[ -z "${JWT_SECRET:-}" ]]; then
  echo "Set JWT_SECRET in .env (e.g. openssl rand -hex 32)"
  exit 1
fi

if [[ "${DB_BACKEND:-supabase}" == "supabase" ]]; then
  if [[ -z "${SUPABASE_DB_CONNECTION_STRING:-}" ]]; then
    echo "Set SUPABASE_DB_CONNECTION_STRING in .env (Supabase → Database → Connection string)"
    exit 1
  fi
fi

export REACT_APP_BACKEND_URL="${REACT_APP_BACKEND_URL:-$BASE_URL}"

echo "Building for ${BASE_URL}..."
docker compose build --build-arg "REACT_APP_BACKEND_URL=${REACT_APP_BACKEND_URL}"
docker compose up -d

echo "Deployed. Health: ${BASE_URL}/health"
