import 'package:flutter/material.dart';
import '../utils/app_error.dart';
import '../utils/theme.dart';
import 'fintech_components.dart';

/// Full-page (or full-section) error state — replaces a screen's content
/// when its data failed to load, explaining what went wrong and offering a
/// way forward instead of leaving the user looking at an empty screen.
class AppErrorView extends StatelessWidget {
  const AppErrorView({
    super.key,
    required this.error,
    this.onRetry,
    this.retryLabel = 'Try Again',
    this.secondaryActionLabel,
    this.onSecondaryAction,
  });

  final AppError error;
  final VoidCallback? onRetry;
  final String retryLabel;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  Color _color() => switch (error.kind) {
        AppErrorKind.forbidden || AppErrorKind.server || AppErrorKind.unknown => AppColors.error,
        AppErrorKind.notFound => AppColors.info,
        _ => AppColors.warning,
      };

  @override
  Widget build(BuildContext context) {
    final color = _color();
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(error.icon, size: 34, color: color),
            ),
            const SizedBox(height: AppSpacing.xl),
            Text(
              error.title,
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              error.message,
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: AppSpacing.xl),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: Text(retryLabel),
                ),
              ),
            ],
            if (onSecondaryAction != null && secondaryActionLabel != null) ...[
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                onPressed: onSecondaryAction,
                child: Text(secondaryActionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Inline error banner for in-flow failures (form submission, an action
/// button, a sub-section of an otherwise-loaded page) where replacing the
/// whole screen would be overkill.
class AppErrorBanner extends StatelessWidget {
  const AppErrorBanner({
    super.key,
    required this.error,
    this.onRetry,
    this.retryLabel = 'Retry',
  });

  final AppError error;
  final VoidCallback? onRetry;
  final String retryLabel;

  FintechBannerType get _type => switch (error.kind) {
        AppErrorKind.notFound => FintechBannerType.info,
        AppErrorKind.forbidden || AppErrorKind.server || AppErrorKind.unknown => FintechBannerType.error,
        _ => FintechBannerType.warning,
      };

  @override
  Widget build(BuildContext context) {
    return FintechBanner(
      type: _type,
      icon: error.icon,
      title: error.title,
      message: error.message,
      child: onRetry == null
          ? null
          : Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 16),
                label: Text(retryLabel),
              ),
            ),
    );
  }
}
