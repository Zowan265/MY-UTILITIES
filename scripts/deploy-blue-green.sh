#!/usr/bin/env bash
# Blue/green deploy: build new image, health-check, switch traffic, retire old slot.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

ACTIVE_FILE="${DEPLOY_STATE_DIR:-$ROOT/.deploy}/active_slot"
mkdir -p "$(dirname "$ACTIVE_FILE")"
ACTIVE="$(cat "$ACTIVE_FILE" 2>/dev/null || echo blue)"
NEXT=$([[ "$ACTIVE" == "blue" ]] && echo green || echo blue)

BLUE_PORT="${BLUE_PORT:-8081}"
GREEN_PORT="${GREEN_PORT:-8082}"
PUBLIC_PORT="${PUBLIC_PORT:-80}"
HEALTH_PATH="${HEALTH_PATH:-/api/health}"

if [[ ! -f .env ]]; then
  echo "Copy deploy/utilities.mw.env.example to .env first."
  exit 1
fi

echo "Active slot: $ACTIVE -> deploying $NEXT"
export REACT_APP_BACKEND_URL="${REACT_APP_BACKEND_URL:-https://${DOMAIN:-utilities.mw}}"
docker compose -f docker-compose.yml -f docker-compose.blue-green.yml build app

TARGET_PORT=$([[ "$NEXT" == "blue" ]] && echo "$BLUE_PORT" || echo "$GREEN_PORT")
SERVICE="app_${NEXT}"

docker compose -f docker-compose.yml -f docker-compose.blue-green.yml up -d "$SERVICE" mongodb

echo "Waiting for $SERVICE on port $TARGET_PORT..."
for _ in $(seq 1 30); do
  if curl -fsS "http://127.0.0.1:${TARGET_PORT}${HEALTH_PATH}" >/dev/null; then
    break
  fi
  sleep 2
done

if ! curl -fsS "http://127.0.0.1:${TARGET_PORT}${HEALTH_PATH}" >/dev/null; then
  echo "Health check failed for $SERVICE"
  exit 1
fi

echo "$NEXT" > "$ACTIVE_FILE"
echo "Switching public port $PUBLIC_PORT -> $TARGET_PORT"
docker compose -f docker-compose.yml -f docker-compose.blue-green.yml up -d "proxy_${NEXT}"

OLD=$([[ "$NEXT" == "blue" ]] && echo green || echo blue)
docker compose -f docker-compose.yml -f docker-compose.blue-green.yml stop "app_${OLD}" "proxy_${OLD}" || true

echo "Blue/green deploy complete. Active slot: $NEXT"
