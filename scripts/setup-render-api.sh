#!/usr/bin/env bash
# Configure Render API access for deploy automation scripts.
# Requires an API key from https://dashboard.render.com/u/settings#api-keys
# Cursor MCP login is OAuth (Settings → MCP → Connect), not this API key.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENV_FILE="$ROOT/.env"
SERVICE_ID="${RENDER_SERVICE_ID:-srv-d99q481o3t8c73fphtt0}"
API_KEYS_URL="https://dashboard.render.com/u/settings#api-keys"

upsert_env() {
  local key="$1"
  local value="$2"
  python3 - "$ENV_FILE" "$key" "$value" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
key = sys.argv[2]
value = sys.argv[3]
lines = path.read_text().splitlines() if path.exists() else []
out = []
found = False
for line in lines:
    if line.startswith(f"{key}="):
        out.append(f"{key}={value}")
        found = True
    else:
        out.append(line)
if not found:
    if out and out[-1].strip():
        out.append("")
    out.append(f"{key}={value}")
path.write_text("\n".join(out) + "\n")
PY
}

load_existing_key() {
  if [ -n "${RENDER_API_KEY:-}" ]; then
    return 0
  fi
  if [ -f "$ENV_FILE" ]; then
    RENDER_API_KEY="$(grep -E '^RENDER_API_KEY=' "$ENV_FILE" | cut -d= -f2- | tr -d '"' | tr -d "'" || true)"
    export RENDER_API_KEY
  fi
}

verify_api_key() {
  local response http_code body
  response="$(curl -s -w '\n%{http_code}' \
    -H "Authorization: Bearer $RENDER_API_KEY" \
    -H "Accept: application/json" \
    "https://api.render.com/v1/services?limit=5")"
  http_code="$(printf '%s' "$response" | tail -1)"
  body="$(printf '%s' "$response" | sed '$d')"
  if [ "$http_code" != "200" ]; then
    echo "ERROR: Render API rejected the key (HTTP $http_code)."
    [ -n "$body" ] && echo "$body"
    return 1
  fi
  local count
  count="$(printf '%s' "$body" | jq 'length')"
  echo "OK: API key valid — $count service(s) visible."
  printf '%s' "$body" | jq -r '.[].service.name' 2>/dev/null | sed 's/^/  - /' || true
}

echo "Render API access setup"
echo "======================="
echo ""

load_existing_key

if [ -z "${RENDER_API_KEY:-}" ]; then
  echo "No RENDER_API_KEY found."
  echo ""
  echo "1. Open: $API_KEYS_URL"
  echo "2. Click \"Create API Key\" (name it e.g. \"MY-UTILITIES MCP\")"
  echo "3. Copy the key (shown once, starts with rnd_)"
  echo ""
  if command -v open >/dev/null 2>&1; then
    open "$API_KEYS_URL" >/dev/null 2>&1 || true
    echo "(Opened the API keys page in your browser.)"
    echo ""
  fi
  read -r -s -p "Paste your Render API key: " RENDER_API_KEY
  echo ""
  if [ -z "$RENDER_API_KEY" ]; then
    echo "ERROR: No API key provided."
    exit 1
  fi
  export RENDER_API_KEY
fi

echo "Verifying API key..."
verify_api_key

if [ ! -f "$ENV_FILE" ]; then
  cp "$ROOT/.env.example" "$ENV_FILE"
  echo "Created $ENV_FILE from .env.example"
fi

upsert_env "RENDER_API_KEY" "$RENDER_API_KEY"
upsert_env "RENDER_SERVICE_ID" "$SERVICE_ID"
chmod 600 "$ENV_FILE" 2>/dev/null || true

echo ""
echo "Saved to $ENV_FILE:"
echo "  RENDER_API_KEY=***"
echo "  RENDER_SERVICE_ID=$SERVICE_ID"
echo ""
echo "Deploy scripts will use RENDER_API_KEY from this file."
echo ""
echo "Cursor MCP login (no auth-code paste):"
echo "  Settings → MCP → Connect on \"render\""
echo "  Approve the Render prompt in your browser."
echo "  The project MCP config uses official Cursor OAuth (client id: cursor),"
echo "  not mcp-remote, so it will not ask you to paste an authorization code."
echo ""
echo "Optional: trigger Google OAuth env sync + deploy:"
echo "  ./scripts/render-google-oauth.sh"
