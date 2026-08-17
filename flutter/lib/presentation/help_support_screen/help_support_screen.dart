import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../constants/support_contact.dart';
import '../../theme/app_theme.dart';

class HelpSupportScreen extends StatefulWidget {
  const HelpSupportScreen({super.key});

  @override
  State<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends State<HelpSupportScreen> {
  int? _expandedFaq;

  final List<_FaqItem> _faqs = const [
    _FaqItem(
      question: 'How do I buy electricity tokens?',
      answer:
          'Tap "Electricity" on the home screen or bottom navigation. Enter your ESCOM meter number, select or type an amount, then confirm with your Payment PIN. Your token will be displayed and copied to clipboard automatically.',
    ),
    _FaqItem(
      question: 'How do I pay my water bill?',
      answer:
          'Tap "Water" on the home screen or bottom navigation. Enter your water account number, enter the amount, then confirm with your Payment PIN. Payment confirmation will appear immediately.',
    ),
    _FaqItem(
      question: 'How do I subscribe to DStv/GOtv/Startimes?',
      answer:
          'Tap "TV" on the home screen or bottom navigation. Select your TV provider, enter your smart card number, choose a package, and confirm with your Payment PIN.',
    ),
    _FaqItem(
      question: 'How do I set up a Payment PIN?',
      answer:
          'Go to Profile → Payment PIN. If no PIN is set, you\'ll be prompted to create one. Enter a 4-digit PIN twice to confirm. You can change your PIN at any time from the same menu.',
    ),
    _FaqItem(
      question: 'How do I enable biometric authentication?',
      answer:
          'Go to Profile → Preferences → Biometric Login and toggle it on. Your device must support fingerprint or face recognition. Once enabled, you can use biometrics instead of your PIN to authorize payments.',
    ),
    _FaqItem(
      question: 'What is the low balance alert?',
      answer:
          'SmartPay alerts you when your account balance falls below a set threshold (default MWK 5,000). You can adjust this threshold in Profile → Preferences → Low Balance Alert.',
    ),
    _FaqItem(
      question: 'How do I view my transaction history?',
      answer:
          'Tap "History" in the bottom navigation. All your past transactions are listed with date, amount, and status. Tap any transaction to view full details and download a PDF receipt.',
    ),
    _FaqItem(
      question: 'Can I save my meter/account numbers?',
      answer:
          'Yes! Go to Profile → Payment Methods to save and manage your electricity meters, water accounts, and TV smart cards. Saved methods appear as quick-select options during payment.',
    ),
    _FaqItem(
      question: 'What happens if I lose internet during a payment?',
      answer:
          'SmartPay has an offline queue. If you lose connectivity, your payment is saved locally and automatically processed when your connection is restored. A yellow banner shows queued payments.',
    ),
    _FaqItem(
      question: 'How do I download a payment receipt?',
      answer:
          'Go to History, tap any completed transaction, then tap "Download Receipt". A PDF receipt will be saved to your device or downloaded in your browser.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF1A1A1A)),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Help & Support',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1A1A1A),
          ),
        ),
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _buildHeroCard()),
          SliverToBoxAdapter(child: _buildContactSection()),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
              child: Text(
                'Frequently Asked Questions',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF1A1A1A),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => _buildFaqItem(index),
                childCount: _faqs.length,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroCard() {
    return Container(
      margin: const EdgeInsets.all(20),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF226D64), Color(0xFF99E1D9)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withAlpha(60),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(30),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.support_agent_rounded,
              color: Colors.white,
              size: 28,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'We\'re here to help',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Available 24/7 for all your SmartPay queries',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: Colors.white.withAlpha(204),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContactSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Contact Us',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1A1A1A),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(10),
                  blurRadius: 12,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              children: [
                _ContactTile(
                  icon: Icons.phone_outlined,
                  iconColor: AppTheme.primary,
                  title: 'Call Us',
                  subtitle: SupportContact.displayPhone,
                  onTap: () => _launchUrl(SupportContact.telUrl),
                ),
                const Divider(height: 1, indent: 68, color: Color(0xFFF0F0F0)),
                _ContactTile(
                  icon: Icons.email_outlined,
                  iconColor: const Color(0xFF1565C0),
                  title: 'Email Support',
                  subtitle: SupportContact.supportEmail,
                  onTap: () => _launchUrl(SupportContact.mailtoUrl),
                ),
                const Divider(height: 1, indent: 68, color: Color(0xFFF0F0F0)),
                _ContactTile(
                  icon: Icons.chat_bubble_outline_rounded,
                  iconColor: const Color(0xFF25D366),
                  title: 'WhatsApp',
                  subtitle: 'Chat with us on WhatsApp',
                  onTap: () => _launchUrl(
                    '${SupportContact.whatsAppUrl}?text=${Uri.encodeComponent(SupportContact.whatsAppPrefill)}',
                  ),
                  isLast: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFaqItem(int index) {
    final faq = _faqs[index];
    final isExpanded = _expandedFaq == index;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(8),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: ExpansionTile(
          key: Key('faq_$index'),
          initiallyExpanded: isExpanded,
          onExpansionChanged: (expanded) {
            setState(() => _expandedFaq = expanded ? index : null);
          },
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          leading: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: AppTheme.primary.withAlpha(15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Text(
                '${index + 1}',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
              ),
            ),
          ),
          title: Text(
            faq.question,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF1A1A1A),
            ),
          ),
          iconColor: AppTheme.primary,
          collapsedIconColor: const Color(0xFF9E9E9E),
          children: [
            Text(
              faq.answer,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                color: const Color(0xFF616161),
                height: 1.6,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _launchUrl(String url) async {
    try {
      await launchUrl(Uri.parse(url));
    } catch (_) {}
  }
}

class _FaqItem {
  final String question;
  final String answer;
  const _FaqItem({required this.question, required this.answer});
}

class _ContactTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool isLast;

  const _ContactTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: iconColor.withAlpha(20),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 18, color: iconColor),
      ),
      title: Text(
        title,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: const Color(0xFF1A1A1A),
        ),
      ),
      subtitle: Text(
        subtitle,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 12,
          color: AppTheme.textMuted,
        ),
      ),
      trailing: const Icon(
        Icons.chevron_right_rounded,
        size: 20,
        color: Color(0xFFBDBDBD),
      ),
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    );
  }
}
