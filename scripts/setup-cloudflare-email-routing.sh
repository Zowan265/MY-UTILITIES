#!/usr/bin/env bash
# Set up Cloudflare Email Routing for utilities.mw so support@ and info@
# addresses forward to a real inbox (info.utilities.mw@gmail.com by default).
#
# Do NOT add noreply@ to LOCAL_PARTS. Outbound OTP/transactional mail is sent
# from noreply@utilities.mw with no Reply-To; leaving that address unrouted
# means accidental replies are dropped instead of reaching a monitored inbox.
#
# Requires a Cloudflare API Token (not the legacy Global API Key) with:
#   - Zone > Zone > Read
#   - Zone > Email Routing Rules > Edit
#   - Account > Email Routing Addresses > Edit
# Create one at: https://dash.cloudflare.com/profile/api-tokens
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENV_FILE="$ROOT/.env"
DOMAIN="${CF_EMAIL_DOMAIN:-utilities.mw}"
DEST_EMAIL="${CF_EMAIL_DESTINATION:-info.utilities.mw@gmail.com}"
LOCAL_PARTS="${CF_EMAIL_LOCAL_PARTS:-support info}"
API="https://api.cloudflare.com/client/v4"
TOKEN_URL="https://dash.cloudflare.com/profile/api-tokens"

upsert_env() {
  local key="$1" value="$2"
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

load_existing_token() {
  if [ -n "${CLOUDFLARE_API_TOKEN:-}" ]; then
    return 0
  fi
  if [ -f "$ENV_FILE" ]; then
    CLOUDFLARE_API_TOKEN="$(grep -E '^CLOUDFLARE_API_TOKEN=' "$ENV_FILE" | cut -d= -f2- | tr -d '"' | tr -d "'" || true)"
    export CLOUDFLARE_API_TOKEN
  fi
}

cf() {
  # cf METHOD path [json-body]
  local method="$1" path="$2" body="${3:-}"
  if [ -n "$body" ]; then
    curl -s -X "$method" "$API$path" \
      -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" \
      -H "Content-Type: application/json" \
      --data "$body"
  else
    curl -s -X "$method" "$API$path" \
      -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN"
  fi
}

require_jq() {
  command -v jq >/dev/null 2>&1 || { echo "ERROR: jq is required. Install with: brew install jq" >&2; exit 1; }
}

echo "Cloudflare Email Routing setup for $DOMAIN"
echo "==========================================="
echo ""

require_jq
load_existing_token

if [ -z "${CLOUDFLARE_API_TOKEN:-}" ]; then
  echo "No CLOUDFLARE_API_TOKEN found."
  echo ""
  echo "1. Open: $TOKEN_URL"
  echo "2. Click \"Create Token\" > \"Create Custom Token\""
  echo "3. Permissions needed:"
  echo "     Zone    | Zone                  | Read"
  echo "     Zone    | Email Routing Rules   | Edit"
  echo "     Account | Email Routing Addresses | Edit"
  echo "4. Zone Resources: Include > Specific zone > $DOMAIN"
  echo "5. Copy the token (shown once)"
  echo ""
  if command -v open >/dev/null 2>&1; then
    open "$TOKEN_URL" >/dev/null 2>&1 || true
    echo "(Opened the API tokens page in your browser.)"
    echo ""
  fi
  read -r -s -p "Paste your Cloudflare API token: " CLOUDFLARE_API_TOKEN
  echo ""
  if [ -z "$CLOUDFLARE_API_TOKEN" ]; then
    echo "ERROR: No token provided." >&2
    exit 1
  fi
  export CLOUDFLARE_API_TOKEN
fi

echo "Verifying token..."
verify_resp="$(cf GET /user/tokens/verify)"
if [ "$(echo "$verify_resp" | jq -r '.success')" != "true" ]; then
  echo "ERROR: Token verification failed:" >&2
  echo "$verify_resp" | jq -r '.errors' >&2
  exit 1
fi
echo "OK: token is valid."

if [ ! -f "$ENV_FILE" ]; then
  cp "$ROOT/.env.example" "$ENV_FILE"
  echo "Created $ENV_FILE from .env.example"
fi
upsert_env "CLOUDFLARE_API_TOKEN" "$CLOUDFLARE_API_TOKEN"
chmod 600 "$ENV_FILE" 2>/dev/null || true

echo ""
echo "Looking up zone for $DOMAIN..."
zone_resp="$(cf GET "/zones?name=$DOMAIN")"
zone_id="$(echo "$zone_resp" | jq -r '.result[0].id // empty')"
account_id="$(echo "$zone_resp" | jq -r '.result[0].account.id // empty')"
if [ -z "$zone_id" ] || [ "$zone_id" = "null" ]; then
  echo "ERROR: Could not find zone for $DOMAIN. Response:" >&2
  echo "$zone_resp" | jq . >&2
  exit 1
fi
echo "OK: zone_id=$zone_id account_id=$account_id"

echo ""
echo "Enabling Email Routing on the zone..."
enable_resp="$(cf POST "/zones/$zone_id/email/routing/enable" '{}')"
if [ "$(echo "$enable_resp" | jq -r '.success')" = "true" ]; then
  echo "OK: Email Routing enabled (status: $(echo "$enable_resp" | jq -r '.result.status // "unknown"'))."
else
  # Common benign case: already enabled
  if echo "$enable_resp" | jq -e '.errors[]?.message | test("already enabled"; "i")' >/dev/null 2>&1; then
    echo "OK: Email Routing was already enabled."
  else
    echo "WARNING: could not confirm enable step:" >&2
    echo "$enable_resp" | jq . >&2
  fi
fi

echo ""
echo "Checking destination address $DEST_EMAIL..."
addr_list="$(cf GET "/accounts/$account_id/email/routing/addresses")"
existing_id="$(echo "$addr_list" | jq -r --arg e "$DEST_EMAIL" '.result[]? | select(.email == $e) | .id' | head -1)"
if [ -n "$existing_id" ]; then
  verified="$(echo "$addr_list" | jq -r --arg e "$DEST_EMAIL" '.result[]? | select(.email == $e) | .verified')"
  if [ "$verified" != "null" ] && [ -n "$verified" ]; then
    echo "OK: $DEST_EMAIL already verified."
  else
    echo "PENDING: $DEST_EMAIL exists but is not verified yet. Check that inbox for a Cloudflare verification email."
  fi
else
  create_addr_resp="$(cf POST "/accounts/$account_id/email/routing/addresses" "{\"email\":\"$DEST_EMAIL\"}")"
  if [ "$(echo "$create_addr_resp" | jq -r '.success')" = "true" ]; then
    echo "Created destination address $DEST_EMAIL."
    echo "ACTION REQUIRED: Cloudflare just sent a verification email to $DEST_EMAIL — open it and click Verify."
  else
    echo "WARNING: could not create destination address:" >&2
    echo "$create_addr_resp" | jq . >&2
  fi
fi

echo ""
echo "Creating routing rules..."
rules_resp="$(cf GET "/zones/$zone_id/email/routing/rules")"
for LOCAL in $LOCAL_PARTS; do
  ADDR="$LOCAL@$DOMAIN"
  already="$(echo "$rules_resp" | jq -r --arg a "$ADDR" '.result[]? | select(.matchers[]?.value == $a) | .id' | head -1)"
  if [ -n "$already" ]; then
    echo "  - $ADDR: rule already exists, skipping."
    continue
  fi
  rule_body=$(cat <<JSON
{
  "actions": [{"type": "forward", "value": ["$DEST_EMAIL"]}],
  "matchers": [{"type": "literal", "field": "to", "value": "$ADDR"}],
  "enabled": true,
  "name": "Forward $ADDR to $DEST_EMAIL"
}
JSON
)
  rule_resp="$(cf POST "/zones/$zone_id/email/routing/rules" "$rule_body")"
  if [ "$(echo "$rule_resp" | jq -r '.success')" = "true" ]; then
    echo "  - $ADDR -> $DEST_EMAIL: created."
  else
    echo "  - $ADDR: FAILED" >&2
    echo "$rule_resp" | jq . >&2
  fi
done

echo ""
echo "Done. Summary:"
echo "  Domain:      $DOMAIN"
echo "  Destination: $DEST_EMAIL"
for LOCAL in $LOCAL_PARTS; do
  echo "  Forwarding:  $LOCAL@$DOMAIN -> $DEST_EMAIL"
done
echo ""
echo "If $DEST_EMAIL isn't verified yet, check that inbox and click the Cloudflare"
echo "verification link — forwarding won't work until it's verified."
