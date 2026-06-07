#!/usr/bin/env bash
# Starts a Cloudflare quick tunnel to the local backend (port 8001) and writes
# the public URL into the Flutter app config, so a PHYSICAL device can reach the
# Mac backend over ANY network (no LAN IP / hotspot dependency).
#
# Usage:  bash scripts/start-tunnel.sh
# Keep this terminal open — closing it stops the tunnel.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="$ROOT/lib/config/api_config.dart"
DART_DEFINES="$ROOT/dart_defines.dev.json"
PORT="${BACKEND_PORT:-8001}"

if ! command -v cloudflared >/dev/null 2>&1; then
  echo "cloudflared not installed. Run: brew install cloudflared" >&2
  exit 1
fi

LOG="$(mktemp -t cloudflared-tunnel)"
CF_PID=""
cleanup() {
  [[ -n "$CF_PID" ]] && kill "$CF_PID" 2>/dev/null || true
  rm -f "$LOG"
  # Reset the stored tunnel URL so a later LAN build doesn't hit a dead tunnel.
  perl -i -pe "s#static const String tunnelUrl = '[^']*'#static const String tunnelUrl = ''#" "$CONFIG" 2>/dev/null || true
  if [[ -f "$DART_DEFINES" ]]; then
    perl -ni -e 'print unless /"TUNNEL_URL"\s*:/' "$DART_DEFINES" 2>/dev/null || true
  fi
  echo ""
  echo "Tunnel stopped. Cleared tunnel URL from api_config.dart + dart_defines.dev.json."
}
trap cleanup EXIT INT TERM

echo "Starting Cloudflare tunnel → http://localhost:$PORT ..."
cloudflared tunnel --url "http://localhost:$PORT" --no-autoupdate >"$LOG" 2>&1 &
CF_PID=$!

URL=""
for _ in $(seq 1 30); do
  # The assigned hostname is a random multi-word subdomain; exclude cloudflared's
  # control endpoint (api.trycloudflare.com).
  URL="$(grep -oE 'https://[a-z0-9-]+\.trycloudflare\.com' "$LOG" | grep -v '://api\.trycloudflare\.com' | head -1 || true)"
  [[ -n "$URL" ]] && break
  kill -0 "$CF_PID" 2>/dev/null || { echo "cloudflared exited unexpectedly:" >&2; cat "$LOG" >&2; exit 1; }
  sleep 1
done

if [[ -z "$URL" ]]; then
  echo "Could not obtain a tunnel URL within 30s. cloudflared output:" >&2
  cat "$LOG" >&2
  exit 1
fi

# Persist the URL into the Dart config + dart-define file.
perl -i -pe "s#static const String tunnelUrl = '[^']*'#static const String tunnelUrl = '$URL'#" "$CONFIG"
if [[ -f "$DART_DEFINES" ]]; then
  if grep -q '"TUNNEL_URL"' "$DART_DEFINES"; then
    perl -i -pe "s#(\"TUNNEL_URL\"\s*:\s*)\"[^\"]*\"#\${1}\"$URL\"#" "$DART_DEFINES"
  else
    perl -0777 -i -pe "s#\{#\{\n  \"TUNNEL_URL\": \"$URL\",#" "$DART_DEFINES"
  fi
fi

echo ""
echo "✅ Tunnel live: $URL"
echo "   App API base: $URL/api"
echo "   Updated: lib/config/api_config.dart"
[[ -f "$DART_DEFINES" ]] && echo "            dart_defines.dev.json"
echo ""
echo "Next: in ANOTHER terminal, fully rebuild the app:"
echo "   cd $ROOT && flutter clean && flutter run"
echo ""
echo "Keep THIS terminal open — closing it stops the tunnel."
echo "(Quick-tunnel URLs change each run, so re-run flutter after restarting this.)"
echo ""

wait "$CF_PID"
