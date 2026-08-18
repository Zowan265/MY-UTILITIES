import 'package:flutter/material.dart';
import '../constants/marketing_images.dart';
import '../services/api_service.dart';
import '../models/models.dart';
import '../utils/app_error.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
import 'buy_token_screen.dart';
import 'qr_code_tab.dart';
import 'insights_tab.dart';
import 'subscriptions_tab.dart';
import 'monitoring_tab.dart';
import 'organization_tab.dart';
import 'saved_accounts_screen.dart';
import '../widgets/error_states.dart';
import '../widgets/fintech_components.dart';
import '../widgets/lifestyle_photo.dart';
import '../utils/ios_ui.dart';

class ServicesTab extends StatefulWidget {
  const ServicesTab({super.key});

  @override
  State<ServicesTab> createState() => _ServicesTabState();
}

class _ServicesTabState extends State<ServicesTab> {
  List<Provider> _providers = [];
  bool _loading = true;
  AppError? _error;

  @override
  void initState() {
    super.initState();
    _loadProviders();
  }

  Future<void> _loadProviders() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final providers = await ApiService.getProviders();
      if (mounted) {
        setState(() {
          _providers = providers;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is ApiException ? e.error : AppError.fromException(e);
          _loading = false;
        });
      }
    }
  }

  void _navigateToProvider(Provider provider) {
    AppNavigation.push(context, BuyTokenScreen(provider: provider));
  }

  @override
  Widget build(BuildContext context) {
    final electricity = _providers.where((p) => p.type == 'electricity').toList();
    final water = _providers.where((p) => p.type == 'water').toList();
    final tv = _providers.where((p) => p.type == 'tv').toList();
    final tax = _providers.where((p) => p.type == 'tax').toList();
    final bottomPad = 96 + MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: iosTabAppBar(context: context, title: 'Pay a household bill', large: true),
      body: RefreshIndicator(
        onRefresh: _loadProviders,
        color: AppColors.primary,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? ListView(
                children: [
                  SizedBox(
                    height: MediaQuery.of(context).size.height * 0.65,
                    child: AppErrorView(error: _error!, onRetry: _loadProviders),
                  ),
                ],
              )
            : ListView(
                padding: EdgeInsets.fromLTRB(16, 16, 16, bottomPad),
                children: [
                  _buildQuickActionsSection(),
                  const SizedBox(height: 24),
                  _buildSection(
                    'Electricity',
                    'Prepaid ESCOM units on your phone in seconds.',
                    Icons.bolt,
                    AppColors.electricity,
                    electricity,
                    photoUrl: MarketingImages.heroPower,
                  ),
                  const SizedBox(height: 24),
                  _buildSection(
                    'Water',
                    'Pay LWB, BWB and NRWB without leaving home.',
                    Icons.water_drop,
                    AppColors.water,
                    water,
                    photoUrl: MarketingImages.water,
                  ),
                  const SizedBox(height: 24),
                  _buildSection(
                    'TV packages',
                    'Renew DStv or GOtv before kickoff.',
                    Icons.tv,
                    AppColors.tv,
                    tv,
                    photoUrl: MarketingImages.tv,
                  ),
                  const SizedBox(height: 24),
                  _buildSection(
                    'Tax & household extras',
                    'MRA payments in the same simple pay flow.',
                    Icons.account_balance,
                    AppColors.tax,
                    tax,
                    photoUrl: MarketingImages.kitchen,
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildQuickActionsSection() {
    const actions = <Map<String, dynamic>>[
      {'label': 'Saved', 'icon': Icons.bookmark_outline, 'color': AppColors.primary, 'screen': 'saved'},
      {'label': 'QR Code', 'icon': Icons.qr_code, 'color': AppColors.info, 'screen': 'qr'},
      {'label': 'Insights', 'icon': Icons.insights, 'color': AppColors.tv, 'screen': 'insights'},
      {'label': 'TV Subs', 'icon': Icons.tv, 'color': AppColors.tv, 'screen': 'subscriptions'},
      {'label': 'Monitoring', 'icon': Icons.monitor_heart_outlined, 'color': AppColors.error, 'screen': 'monitoring'},
      {'label': 'Family', 'icon': Icons.groups, 'color': AppColors.tax, 'screen': 'organization'},
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FintechSectionLabel(title: 'Quick Actions'),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 0.88,
          ),
          itemCount: actions.length,
          itemBuilder: (context, index) {
            final action = actions[index];
            return FintechQuickAction(
              title: action['label'] as String,
              icon: action['icon'] as IconData,
              color: action['color'] as Color,
              compact: true,
              onTap: () => _navigateToScreen(action['screen'] as String),
            );
          },
        ),
      ],
    );
  }

  void _navigateToScreen(String screen) {
    final Widget? page = switch (screen) {
      'qr' => const QRCodeTab(),
      'insights' => const InsightsTab(),
      'subscriptions' => const SubscriptionsTab(),
      'monitoring' => const MonitoringTab(),
      'organization' => const OrganizationTab(),
      'saved' => const SavedAccountsScreen(),
      _ => null,
    };
    if (page != null) {
      AppNavigation.push(context, page);
    }
  }

  Widget _buildSection(
    String title,
    String subtitle,
    IconData icon,
    Color color,
    List<Provider> providers, {
    String? photoUrl,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (photoUrl != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 110,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  LifestylePhoto(photoUrl),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F2E2B).withValues(alpha: 0.45),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(icon, color: Colors.white, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                title,
                                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                              Text(
                                subtitle,
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Colors.white.withValues(alpha: 0.85),
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ] else
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        if (photoUrl == null) const SizedBox(height: 16),
        if (providers.isEmpty)
          FintechEmptyState(
            icon: Icons.inbox_outlined,
            title: 'No ${title.toLowerCase()} providers available',
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.05,
            ),
            itemCount: providers.length,
            itemBuilder: (context, index) {
              return _buildProviderCard(providers[index], icon, color, isDark);
            },
          ),
      ],
    );
  }

  Widget _buildProviderCard(Provider provider, IconData icon, Color color, bool isDark) {
    return FintechCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      onTap: () => _navigateToProvider(provider),
      accentColor: color,
      interactive: true,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(height: 8),
          Text(
            provider.name,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 12),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          const FintechStatusBadge(status: 'Available'),
        ],
      ),
    );
  }
}
