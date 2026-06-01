/// API target for the app. Edit this file for local development.
class ApiConfig {
  /// `true` → http://127.0.0.1:8001/api (simulator) or [localPcIp]:8001 (physical device)
  /// `false` → https://utilities.mw/api
  static const bool useLocalBackend = true;

  /// Mac Wi‑Fi IP for physical iPhone (run: ./scripts/sync-local-ip.sh)
  static const String localPcIp = '192.168.1.188';

  static const int localPort = 8001;
  static const String productionUrl = 'https://utilities.mw/api';
}
