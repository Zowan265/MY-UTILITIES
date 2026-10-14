import 'package:flutter_test/flutter_test.dart';
import 'package:my_utilities/services/escom_sms_import_service.dart';

void main() {
  test('SMS is not read unless Android, opted in, and permitted', () {
    expect(
      allowEscomSmsRead(isAndroid: false, optedIn: true, permissionGranted: true),
      isFalse,
    );
    expect(
      allowEscomSmsRead(isAndroid: true, optedIn: false, permissionGranted: true),
      isFalse,
    );
    expect(
      allowEscomSmsRead(isAndroid: true, optedIn: true, permissionGranted: false),
      isFalse,
    );
    expect(
      allowEscomSmsRead(isAndroid: true, optedIn: true, permissionGranted: true),
      isTrue,
    );
  });
}
