#!/usr/bin/env bash
# Run the app against local backend (uvicorn on port 8001).
set -euo pipefail
export LANG="${LANG:-en_US.UTF-8}"
export LC_ALL="${LC_ALL:-en_US.UTF-8}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

bash "$ROOT/scripts/sync-local-ip.sh"

# Mac Wi‑Fi IP for physical iPhone (simulator uses 127.0.0.1 automatically in debug).
LAN_IP="${LOCAL_PC_IP:-$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || echo "127.0.0.1")}"

echo "Using API: http://${LAN_IP}:8001/api"
echo "Start backend: cd ../backend && source .venv/bin/activate && python -m uvicorn server:app --reload --host 0.0.0.0 --port 8001"
echo ""

DEVICE="${1:-}"
if [[ -z "$DEVICE" ]]; then
  flutter run \
    --dart-define=USE_LOCAL_BACKEND=true \
    --dart-define=LOCAL_PC_IP="$LAN_IP"
else
  flutter run -d "$DEVICE" \
    --dart-define=USE_LOCAL_BACKEND=true \
    --dart-define=LOCAL_PC_IP="$LAN_IP"
fi
