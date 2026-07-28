import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants/support_contact.dart';
import '../utils/theme.dart';

/// WhatsApp and phone call shortcuts for customer help & support.
class ContactSupportButtons extends StatelessWidget {
  final bool compact;
  final EdgeInsetsGeometry? padding;

  const ContactSupportButtons({
    super.key,
    this.compact = false,
    this.padding,
  });

  Future<void> _open(Uri uri) async {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw Exception('Could not open $uri');
    }
  }

  @override
  Widget build(BuildContext context) {
    final whatsAppUri = Uri.parse(
      '${SupportContact.whatsAppUrl}?text=${Uri.encodeComponent(SupportContact.whatsAppPrefill)}',
    );

    if (compact) {
      return Padding(
        padding: padding ?? EdgeInsets.zero,
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _open(Uri.parse(SupportContact.telUrl)),
                icon: const Icon(Icons.phone_outlined, size: 18),
                label: const Text('Call'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () => _open(whatsAppUri),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF25D366),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.chat_bubble_outline, size: 18),
                label: const Text('WhatsApp'),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: padding ?? EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Need help?',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            'Our support team is available for payments, tokens, and account issues.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondaryLight,
                ),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: () => _open(whatsAppUri),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF25D366),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            icon: const Icon(Icons.chat_bubble_outline),
            label: const Text('Chat on WhatsApp'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _open(Uri.parse(SupportContact.telUrl)),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            icon: const Icon(Icons.phone_outlined),
            label: Text('Call ${SupportContact.displayPhone}'),
          ),
        ],
      ),
    );
  }
}
