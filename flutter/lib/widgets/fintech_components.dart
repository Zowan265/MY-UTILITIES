import 'dart:ui';

import 'package:flutter/material.dart';
import '../utils/theme.dart';
import 'app_background.dart';

/// Uppercase section label — fintech dashboard convention.
class FintechSectionLabel extends StatelessWidget {
  const FintechSectionLabel({
    super.key,
    required this.title,
    this.trailing,
  });

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// Standard fintech surface card with subtle border and optional accent glow.
class FintechCard extends StatelessWidget {
  const FintechCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.onTap,
    this.accentColor,
    this.interactive = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? accentColor;
  final bool interactive;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border = isDark ? AppColors.borderDark : AppColors.borderLight;
    final fill = isDark ? AppColors.cardDark : AppColors.cardLight;

    Widget card = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: interactive && accentColor != null
              ? accentColor!.withValues(alpha: 0.35)
              : border.withValues(alpha: 0.65),
        ),
        boxShadow: isDark
            ? [
                if (accentColor != null)
                  BoxShadow(
                    color: accentColor!.withValues(alpha: 0.08),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
              ]
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: child,
    );

    if (onTap != null) {
      card = Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: card,
        ),
      );
    }
    return card;
  }
}

/// Monospace amount display — numbers are the hero.
class FintechMoneyText extends StatelessWidget {
  const FintechMoneyText({
    super.key,
    required this.amount,
    this.currency = 'MWK',
    this.fontSize = 22,
    this.color,
    this.showCurrency = true,
  });

  final String amount;
  final String currency;
  final double fontSize;
  final Color? color;
  final bool showCurrency;

  @override
  Widget build(BuildContext context) {
    final textColor = color ?? Theme.of(context).colorScheme.onSurface;
    final value = showCurrency ? '$currency $amount' : amount;

    return Text(
      value,
      style: AppTypography.mono(
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
        color: textColor,
      ),
    );
  }
}

/// Compact metric tile for dashboard grids.
class FintechMetricTile extends StatelessWidget {
  const FintechMetricTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.isMoney = false,
    this.compact = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final bool isMoney;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return FintechCard(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(height: 8),
            if (isMoney)
              FintechMoneyText(amount: value, fontSize: 16)
            else
              Text(
                value,
                style: AppTypography.mono(fontSize: 16, fontWeight: FontWeight.w700),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 10),
            ),
          ],
        ),
      );
    }

    return FintechCard(
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isMoney)
                  FintechMoneyText(amount: value, fontSize: 18)
                else
                  Text(
                    value,
                    style: AppTypography.mono(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                const SizedBox(height: 2),
                Text(
                  label.toUpperCase(),
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Quick-action tile for utility categories.
class FintechQuickAction extends StatelessWidget {
  const FintechQuickAction({
    super.key,
    required this.title,
    required this.icon,
    required this.color,
    required this.onTap,
    this.compact = false,
  });

  final String title;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final iconBox = compact ? 40.0 : 48.0;
    final iconSize = compact ? 22.0 : 24.0;
    final verticalPad = compact ? 10.0 : 20.0;
    final titleSize = compact ? 11.0 : 13.0;

    return FintechCard(
      padding: EdgeInsets.symmetric(vertical: verticalPad, horizontal: compact ? 6 : 12),
      onTap: onTap,
      accentColor: color,
      interactive: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: iconBox,
            height: iconBox,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: color.withValues(alpha: 0.2)),
            ),
            child: Icon(icon, color: color, size: iconSize),
          ),
          SizedBox(height: compact ? AppSpacing.sm : AppSpacing.md),
          Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: titleSize),
          ),
        ],
      ),
    );
  }
}

/// Hero welcome card with gradient and glass stats strip (SmartPay home design).
class FintechHeroCard extends StatelessWidget {
  const FintechHeroCard({
    super.key,
    required this.greeting,
    required this.name,
    required this.stats,
    this.avatar,
    this.badge,
    this.primaryMetric,
    this.primaryLabel,
  });

  final String greeting;
  final String name;
  final List<FintechHeroStat> stats;
  final Widget? avatar;
  final Widget? badge;
  /// Optional large metric between the header and stats strip.
  final String? primaryMetric;
  final String? primaryLabel;

  @override
  Widget build(BuildContext context) {
    final brand = context.brandAccent;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: brand.gradient,
        ),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: [
          BoxShadow(
            color: brand.main.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (avatar != null) ...[
                avatar!,
                const SizedBox(width: AppSpacing.md),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      greeting,
                      style: AppTypography.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      name,
                      style: AppTypography.inter(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              if (badge != null) badge!,
            ],
          ),
          if (primaryMetric != null && primaryLabel != null) ...[
            const SizedBox(height: AppSpacing.xl),
            Text(
              primaryLabel!.toUpperCase(),
              style: AppTypography.inter(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.2,
                color: Colors.white.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 6),
            FintechMoneyText(
              amount: primaryMetric!,
              fontSize: 32,
              color: Colors.white,
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  vertical: AppSpacing.lg,
                  horizontal: AppSpacing.md,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
                ),
                child: Row(
                  children: [
                    for (var i = 0; i < stats.length; i++) ...[
                      if (i > 0)
                        Container(
                          width: 1,
                          height: 48,
                          color: Colors.white.withValues(alpha: 0.2),
                        ),
                      Expanded(child: _HeroStatItem(stat: stats[i])),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class FintechHeroStat {
  const FintechHeroStat({
    required this.label,
    required this.value,
    this.isMoney = false,
    this.icon,
  });

  final String label;
  final String value;
  final bool isMoney;
  final IconData? icon;
}

class _HeroStatItem extends StatelessWidget {
  const _HeroStatItem({required this.stat});

  final FintechHeroStat stat;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (stat.icon != null)
          Icon(stat.icon, color: Colors.white.withValues(alpha: 0.85), size: 18),
        if (stat.icon != null) const SizedBox(height: 6),
        stat.isMoney
            ? FintechMoneyText(
                amount: stat.value,
                fontSize: 14,
                color: Colors.white,
                showCurrency: true,
              )
            : Text(
                stat.value,
                style: AppTypography.mono(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
        const SizedBox(height: 4),
        Text(
          stat.label,
          textAlign: TextAlign.center,
          style: AppTypography.inter(
            fontSize: 10,
            fontWeight: FontWeight.w500,
            color: Colors.white.withValues(alpha: 0.65),
          ),
        ),
      ],
    );
  }
}

/// Transaction status pill.
class FintechStatusBadge extends StatelessWidget {
  const FintechStatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final normalized = status.toLowerCase();
    final Color color;
    switch (normalized) {
      case 'completed':
      case 'success':
        color = AppColors.success;
      case 'pending':
      case 'processing':
        color = AppColors.warning;
      case 'failed':
      case 'error':
        color = AppColors.error;
      default:
        color = AppColors.info;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        status.toUpperCase(),
        style: AppTypography.inter(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: color,
        ),
      ),
    );
  }
}

/// Primary CTA with subtle glow — used for FAB / pay actions.
class FintechPayButton extends StatelessWidget {
  const FintechPayButton({
    super.key,
    required this.onPressed,
    this.label = 'Pay',
    this.icon = Icons.bolt,
  });

  final VoidCallback onPressed;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final brand = context.brandAccent;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(28),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: brand.gradient),
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: brand.main.withValues(alpha: 0.45),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 22),
              const SizedBox(width: 8),
              Text(
                label,
                style: AppTypography.inter(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Branded scaffold for payment / auth flows pushed on top of main shell.
class FintechFlowScaffold extends StatelessWidget {
  const FintechFlowScaffold({
    super.key,
    this.appBar,
    required this.body,
    this.subtleBackground = true,
  });

  final PreferredSizeWidget? appBar;
  final Widget body;
  final bool subtleBackground;

  @override
  Widget build(BuildContext context) {
    return AppBackground(
      subtle: subtleBackground,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: appBar,
        body: body,
      ),
    );
  }
}

/// Provider header on buy-token and similar flows.
class FintechProviderHeader extends StatelessWidget {
  const FintechProviderHeader({
    super.key,
    required this.name,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  final String name;
  final String subtitle;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [color.withValues(alpha: 0.85), color],
        ),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Icon(icon, color: Colors.white, size: 28),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: AppTypography.inter(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: Colors.white,
                  ),
                ),
                Text(
                  subtitle.toUpperCase(),
                  style: AppTypography.inter(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.2,
                    color: Colors.white.withValues(alpha: 0.75),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Step indicator for multi-step flows.
class FintechStepIndicator extends StatelessWidget {
  const FintechStepIndicator({
    super.key,
    required this.currentStep,
    required this.labels,
  });

  final int currentStep;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0) Expanded(child: _StepLine(active: currentStep > i)),
          _StepDot(
            step: i + 1,
            label: labels[i],
            active: currentStep >= i + 1,
            completed: currentStep > i + 1,
          ),
        ],
      ],
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({
    required this.step,
    required this.label,
    required this.active,
    required this.completed,
  });

  final int step;
  final String label;
  final bool active;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final inactive = Theme.of(context).textTheme.bodySmall?.color;
    return Column(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: active ? AppColors.primary : inactive?.withValues(alpha: 0.15),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: completed
                ? const Icon(Icons.check, color: Colors.white, size: 16)
                : Text(
                    '$step',
                    style: AppTypography.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : inactive,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label.toUpperCase(),
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: active ? AppColors.primary : inactive,
                fontSize: 9,
              ),
        ),
      ],
    );
  }
}

class _StepLine extends StatelessWidget {
  const _StepLine({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 2,
      margin: const EdgeInsets.only(bottom: 18),
      decoration: BoxDecoration(
        color: active ? AppColors.primary : Theme.of(context).dividerColor,
        borderRadius: BorderRadius.circular(1),
      ),
    );
  }
}

enum FintechBannerType { info, success, warning, error }

/// Contextual banner for verification, waiting, and info states.
class FintechBanner extends StatelessWidget {
  const FintechBanner({
    super.key,
    required this.message,
    required this.icon,
    required this.type,
    this.title,
    this.child,
  });

  final String message;
  final IconData icon;
  final FintechBannerType type;
  final String? title;
  final Widget? child;

  Color get _color => switch (type) {
        FintechBannerType.success => AppColors.success,
        FintechBannerType.warning => AppColors.warning,
        FintechBannerType.error => AppColors.error,
        FintechBannerType.info => AppColors.info,
      };

  @override
  Widget build(BuildContext context) {
    return FintechCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      accentColor: _color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: _color, size: 22),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title != null)
                      Text(
                        title!,
                        style: AppTypography.inter(
                          fontWeight: FontWeight.w700,
                          color: _color,
                        ),
                      ),
                    if (title != null) const SizedBox(height: 4),
                    Text(message, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          if (child != null) ...[const SizedBox(height: AppSpacing.md), child!],
        ],
      ),
    );
  }
}

/// Empty state placeholder.
class FintechEmptyState extends StatelessWidget {
  const FintechEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return FintechCard(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Column(
        children: [
          Icon(icon, size: 48, color: Theme.of(context).textTheme.bodySmall?.color),
          const SizedBox(height: AppSpacing.lg),
          Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
          if (subtitle != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(subtitle!, style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
          ],
          if (action != null) ...[const SizedBox(height: AppSpacing.lg), action!],
        ],
      ),
    );
  }
}

/// Selectable tile for payment methods and options.
class FintechSelectTile extends StatelessWidget {
  const FintechSelectTile({
    super.key,
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FintechCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      accentColor: selected ? color : null,
      interactive: selected,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(icon, color: selected ? color : null, size: 20),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontSize: 15,
                        color: selected ? color : null,
                      ),
                ),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          Icon(
            selected ? Icons.radio_button_checked : Icons.radio_button_off,
            color: selected ? color : Theme.of(context).textTheme.bodySmall?.color,
            size: 20,
          ),
        ],
      ),
    );
  }
}

/// Monospace token / reference display with optional copy.
class FintechTokenDisplay extends StatelessWidget {
  const FintechTokenDisplay({
    super.key,
    required this.token,
    this.label = 'Your Token',
    this.onCopy,
  });

  final String token;
  final String label;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return FintechCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      accentColor: AppColors.success,
      child: Column(
        children: [
          Text(
            label.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: AppColors.success),
          ),
          const SizedBox(height: AppSpacing.sm),
          SelectableText(
            token,
            style: AppTypography.mono(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: 2,
              color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
            ),
            textAlign: TextAlign.center,
          ),
          if (onCopy != null) ...[
            const SizedBox(height: AppSpacing.sm),
            TextButton.icon(onPressed: onCopy, icon: const Icon(Icons.copy, size: 16), label: const Text('Copy')),
          ],
        ],
      ),
    );
  }
}

/// Quick amount chip row helper.
class FintechAmountChip extends StatelessWidget {
  const FintechAmountChip({
    super.key,
    required this.amount,
    required this.onSelected,
  });

  final int amount;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      label: Text(
        'MWK ${amount.toString()}',
        style: AppTypography.mono(fontSize: 12, fontWeight: FontWeight.w500),
      ),
      onPressed: () => onSelected(amount),
      backgroundColor: AppColors.primary.withValues(alpha: 0.08),
      side: BorderSide(color: AppColors.primary.withValues(alpha: 0.2)),
    );
  }
}

/// Profile header card.
class FintechProfileHeader extends StatelessWidget {
  const FintechProfileHeader({
    super.key,
    required this.name,
    required this.subtitle,
    this.badge,
  });

  final String name;
  final String subtitle;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final brand = context.brandAccent;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: brand.gradient,
        ),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: [
          BoxShadow(
            color: brand.main.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: const Icon(Icons.person, color: Colors.white, size: 32),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: AppTypography.inter(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                Text(
                  subtitle,
                  style: AppTypography.inter(
                    fontSize: 13,
                    color: Colors.white.withValues(alpha: 0.75),
                  ),
                ),
                if (badge != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      badge!.toUpperCase(),
                      style: AppTypography.inter(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Grouped settings section.
class FintechSettingsGroup extends StatelessWidget {
  const FintechSettingsGroup({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FintechSectionLabel(title: title),
        const SizedBox(height: AppSpacing.sm),
        FintechCard(
          padding: EdgeInsets.zero,
          child: Column(children: children),
        ),
      ],
    );
  }
}

class FintechSettingsTile extends StatelessWidget {
  const FintechSettingsTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.iconColor = AppColors.primary,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: iconColor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Icon(icon, color: iconColor, size: 18),
      ),
      title: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 15)),
      subtitle: subtitle != null ? Text(subtitle!) : null,
      trailing: trailing ?? (onTap != null ? const Icon(Icons.chevron_right, size: 20) : null),
    );
  }
}
