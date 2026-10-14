#!/usr/bin/env bash
# Set Google OAuth env vars on Render and trigger a deploy.
# Requires RENDER_API_KEY in project root .env or environment.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SERVICE_ID="${RENDER_SERVICE_ID:-}"
GOOGLE_CLIENT_ID="${GOOGLE_CLIENT_ID:-85258223530-o1ckmnks10uguqkjp5kbv92o5e33bpuu.apps.googleusercontent.com}"

if [ -z "${RENDER_API_KEY:-}" ] && [ -f "$ROOT/.env" ]; then
  RENDER_API_KEY="$(grep -E '^RENDER_API_KEY=' "$ROOT/.env" | cut -d= -f2- | tr -d '"' | tr -d "'" || true)"
fi

if [ -z "${RENDER_API_KEY:-}" ]; then
  echo "ERROR: Set RENDER_API_KEY in $ROOT/.env (from https://dashboard.render.com/settings#api-keys)"
  exit 1
fi

if [ -z "$SERVICE_ID" ]; then
  echo "ERROR: Set RENDER_SERVICE_ID to your service id (from https://dashboard.render.com/web/srv-……)."
  exit 1
fi

auth_header="Authorization: Bearer $RENDER_API_KEY"

echo "Setting GOOGLE_CLIENT_ID on service $SERVICE_ID..."
for key in GOOGLE_CLIENT_ID REACT_APP_GOOGLE_CLIENT_ID; do
  payload="$(jq -n --arg v "$GOOGLE_CLIENT_ID" '{value: $v}')"
  curl -sf -X PUT "https://api.render.com/v1/services/$SERVICE_ID/env-vars/$key" \
    -H "$auth_header" \
    -H "Content-Type: application/json" \
    -d "$payload" >/dev/null
  echo "  OK: $key"
done

echo "Triggering deploy..."
response="$(curl -s -w '\n%{http_code}' -X POST "https://api.render.com/v1/services/$SERVICE_ID/deploys" \
  -H "$auth_header" \
  -H "Content-Type: application/json" \
  -d '{"clearCache":"clear"}')"
http_code="$(printf '%s' "$response" | tail -1)"
body="$(printf '%s' "$response" | sed '$d')"
if [ "$http_code" -ge 400 ]; then
  echo "ERROR: deploy request failed (HTTP $http_code): $body"
  exit 1
fi

deploy_id="$(printf '%s' "$body" | jq -r '.id // empty')"
echo "Deploy started: ${deploy_id:-unknown}"

if [ -n "$deploy_id" ]; then
  echo "Waiting for deploy to go live..."
  for _ in $(seq 1 60); do
    status="$(curl -sf "https://api.render.com/v1/services/$SERVICE_ID/deploys/$deploy_id" \
      -H "$auth_header" | jq -r '.status')"
    echo "  status: $status"
    case "$status" in
      live) break ;;
      build_failed|update_failed|pre_deploy_failed|canceled|deactivated)
        echo "ERROR: deploy failed ($status)"
        exit 1
        ;;
    esac
    sleep 10
  done
fi

echo ""
echo "Checking OAuth status..."
for _ in $(seq 1 12); do
  oauth="$(curl -sS -m 15 https://utilities.mw/api/auth/oauth/status || true)"
  echo "  $oauth"
  if echo "$oauth" | grep -q '"google":true'; then
    echo "SUCCESS: Google OAuth is enabled on production."
    exit 0
  fi
  sleep 10
done

echo "WARN: Deploy finished but /api/auth/oauth/status still not google:true — check Render logs."
exit 1
