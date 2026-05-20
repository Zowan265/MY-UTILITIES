import 'package:flutter/foundation.dart';

bool get useIosNativeChrome {
  if (kIsWeb) return false;
  return defaultTargetPlatform == TargetPlatform.iOS;
}
