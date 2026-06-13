/// API target for the app. Edit this file for local development.
class ApiConfig {
  /// `true` → http://127.0.0.1:8001/api (simulator) or [localPcIp]:8001 (physical device)
  /// `false` → https://utilities.mw/api
  static const bool useLocalBackend = true;

  /// Mac Wi‑Fi IP for physical iPhone (run: ./scripts/sync-local-ip.sh)
  static const String localPcIp = '192.168.1.188';

  /// Optional Cloudflare tunnel base URL (e.g. https://xyz.trycloudflare.com).
  /// When set (and [useLocalBackend] is true) the app reaches the local backend
  /// over this URL instead of the LAN IP — works on ANY network, no IP/hotspot
  /// dependency. Set automatically by `./scripts/start-tunnel.sh`. Empty = off.
  static const String tunnelUrl = '';

  static const int localPort = 8001;
  static const String productionUrl = 'https://utilities.mw/api';
}
