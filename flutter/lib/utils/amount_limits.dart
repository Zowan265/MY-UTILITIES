/// Payment amount limits — mirrors backend/utils/amount_limits.py.
class AmountLimits {
  static const double walletMinAmount = 100;
  static const double absoluteMaxSingle = 10000000;
  static const double defaultProviderMin = 100;
  static const double defaultProviderMax = 1000000;

  static String? validateWalletAmount(double? amount) {
    if (amount == null || amount <= 0) {
      return 'Amount must be greater than zero';
    }
    if (amount < walletMinAmount) {
      return 'Minimum amount is MWK ${walletMinAmount.toStringAsFixed(0)}';
    }
    if (amount > absoluteMaxSingle) {
      return 'Maximum amount is MWK ${absoluteMaxSingle.toStringAsFixed(0)}';
    }
    return null;
  }

  static String? validateProviderAmount(
    double? amount, {
    double? minAmount,
    double? maxAmount,
    String? providerName,
  }) {
    if (amount == null || amount <= 0) {
      return 'Amount must be greater than zero';
    }
    final min = minAmount ?? defaultProviderMin;
    final max = maxAmount ?? defaultProviderMax;
    final label = providerName ?? 'provider';
    if (amount < min) {
      return 'Minimum amount for $label is MWK ${min.toStringAsFixed(0)}';
    }
    if (amount > max) {
      return 'Maximum amount for $label is MWK ${max.toStringAsFixed(0)}';
    }
    if (amount > absoluteMaxSingle) {
      return 'Amount exceeds platform maximum of MWK ${absoluteMaxSingle.toStringAsFixed(0)}';
    }
    return null;
  }
}
