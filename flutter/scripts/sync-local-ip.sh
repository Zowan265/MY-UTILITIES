#!/usr/bin/env bash
# Writes your Mac's LAN IP into lib/config/api_config.dart for physical iPhone dev.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="$ROOT/lib/config/api_config.dart"

if [[ ! -f "$CONFIG" ]]; then
  echo "Missing $CONFIG" >&2
  exit 1
fi

# 1) Explicit override always wins.
IP="${LOCAL_PC_IP:-}"

# 2) Otherwise use the interface backing the default route (handles Wi‑Fi,
#    Ethernet, and iPhone hotspot, which is not always en0).
if [[ -z "$IP" ]]; then
  DEFAULT_IFACE="$(route -n get default 2>/dev/null | awk '/interface:/{print $2; exit}')"
  if [[ -n "$DEFAULT_IFACE" ]]; then
    IP="$(ipconfig getifaddr "$DEFAULT_IFACE" 2>/dev/null || true)"
  fi
fi

# 3) Fall back to scanning the common interfaces.
if [[ -z "$IP" ]]; then
  for iface in en0 en1 en2 en3 en4 en5; do
    IP="$(ipconfig getifaddr "$iface" 2>/dev/null || true)"
    [[ -n "$IP" && "$IP" != "127.0.0.1" ]] && break
    IP=""
  done
fi

# Fail loudly rather than writing a stale/wrong address.
if [[ -z "$IP" || "$IP" == "127.0.0.1" ]]; then
  echo "Could not detect a LAN IP. Connect to Wi‑Fi/hotspot, or run:" >&2
  echo "  LOCAL_PC_IP=<your.mac.ip> bash $0" >&2
  exit 1
fi

perl -i -pe "s/static const String localPcIp = '[^']*'/static const String localPcIp = '$IP'/" "$CONFIG"

# Keep the dart-define file in sync so IDE/VS Code launches use the same IP.
DART_DEFINES="$ROOT/dart_defines.dev.json"
if [[ -f "$DART_DEFINES" ]]; then
  perl -i -pe "s/(\"LOCAL_PC_IP\"\s*:\s*)\"[^\"]*\"/\${1}\"$IP\"/" "$DART_DEFINES"
fi

echo "Updated localPcIp → $IP (http://$IP:8001/api)"
echo "  - lib/config/api_config.dart"
[[ -f "$DART_DEFINES" ]] && echo "  - dart_defines.dev.json"
echo "Restart the app (full stop + flutter run), not just hot reload."
