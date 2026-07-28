/// Customer help & support — WhatsApp, phone, and email for SmartPay Utilities.
class SupportContact {
  SupportContact._();

  /// E.164 without leading + (Malawi). Override at build:
  /// --dart-define=SUPPORT_WHATSAPP_NUMBER=265994123079
  static const String whatsappNumberE164 = String.fromEnvironment(
    'SUPPORT_WHATSAPP_NUMBER',
    defaultValue: '265994123079',
  );

  static const String supportEmail = 'support@utilities.mw';

  static String get whatsAppUrl => 'https://wa.me/$whatsappNumberE164';

  static String get telUrl => 'tel:+$whatsappNumberE164';

  static String get mailtoUrl => 'mailto:$supportEmail';

  /// Human-readable number for UI, e.g. +265 994 123 079
  static String get displayPhone {
    final digits = whatsappNumberE164.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('265') && digits.length >= 12) {
      final local = digits.substring(3);
      if (local.length == 9) {
        return '+265 ${local.substring(0, 3)} ${local.substring(3, 6)} ${local.substring(6)}';
      }
    }
    return '+$digits';
  }

  static const String whatsAppPrefill =
      'Hello SmartPay Utilities, I need help with my account or a payment.';
}
