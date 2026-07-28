import 'package:local_auth/local_auth.dart';

final _auth = LocalAuthentication();

Future<bool> checkBiometricAvailability() async {
  try {
    final canCheck = await _auth.canCheckBiometrics;
    final isDeviceSupported = await _auth.isDeviceSupported();
    if (!canCheck && !isDeviceSupported) return false;
    final biometrics = await _auth.getAvailableBiometrics();
    return biometrics.isNotEmpty;
  } catch (_) {
    return false;
  }
}

Future<bool> performBiometricAuth(String reason) async {
  try {
    return await _auth.authenticate(
      localizedReason: reason,
      options: const AuthenticationOptions(
        biometricOnly: false,
        stickyAuth: true,
      ),
    );
  } catch (_) {
    return false;
  }
}
