#!/usr/bin/env bash
# Writes your Mac's LAN IP into lib/config/api_config.dart for physical iPhone dev.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="$ROOT/lib/config/api_config.dart"

IP="${LOCAL_PC_IP:-}"
if [[ -z "$IP" ]]; then
  for iface in en0 en1 en2; do
    IP="$(ipconfig getifaddr "$iface" 2>/dev/null || true)"
    [[ -n "$IP" && "$IP" != "127.0.0.1" ]] && break
  done
fi
IP="${IP:-192.168.1.188}"

if [[ ! -f "$CONFIG" ]]; then
  echo "Missing $CONFIG"
  exit 1
fi

perl -i -pe "s/static const String localPcIp = '[^']*'/static const String localPcIp = '$IP'/" "$CONFIG"

echo "Updated localPcIp → $IP (http://$IP:8001/api)"
echo "Restart the app (full stop + flutter run), not just hot reload."
