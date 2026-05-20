import 'package:flutter/foundation.dart';

/// True on iOS and macOS — use Cupertino-style UI where applicable.
bool get isApplePlatform {
  if (kIsWeb) return false;
  switch (defaultTargetPlatform) {
    case TargetPlatform.iOS:
    case TargetPlatform.macOS:
      return true;
    default:
      return false;
  }
}

/// True on mobile (Android/iOS), not desktop or web.
bool get isMobilePlatform {
  if (kIsWeb) return false;
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
    case TargetPlatform.iOS:
      return true;
    default:
      return false;
  }
}

/// Camera-based QR scanning is only available on mobile.
bool get supportsQrScanner => isMobilePlatform;
