class BalanceEstimate {
  final double estimatedBalanceUnits;
  final int daysSinceCheckIn;
  final double unitsConsumedSinceCheckIn;
  final double tokensBoughtSinceCheckIn;
  final double avgDailyUsage;
  final bool needsRecharge;
  final double rechargeThresholdUnits;
  final int? estimatedDaysRemaining;
  final String lastCheckInDate;
  final double lastCheckInBalance;

  const BalanceEstimate({
    required this.estimatedBalanceUnits,
    required this.daysSinceCheckIn,
    required this.unitsConsumedSinceCheckIn,
    required this.tokensBoughtSinceCheckIn,
    required this.avgDailyUsage,
    required this.needsRecharge,
    required this.rechargeThresholdUnits,
    required this.estimatedDaysRemaining,
    required this.lastCheckInDate,
    required this.lastCheckInBalance,
  });

  factory BalanceEstimate.fromJson(Map<String, dynamic> json) {
    return BalanceEstimate(
      estimatedBalanceUnits:
          (json['estimated_balance_units'] as num?)?.toDouble() ?? 0,
      daysSinceCheckIn: (json['days_since_check_in'] as num?)?.toInt() ?? 0,
      unitsConsumedSinceCheckIn:
          (json['units_consumed_since_check_in'] as num?)?.toDouble() ?? 0,
      tokensBoughtSinceCheckIn:
          (json['tokens_bought_since_check_in'] as num?)?.toDouble() ?? 0,
      avgDailyUsage: (json['avg_daily_usage'] as num?)?.toDouble() ?? 0,
      needsRecharge: json['needs_recharge'] == true,
      rechargeThresholdUnits:
          (json['recharge_threshold_units'] as num?)?.toDouble() ?? 15,
      estimatedDaysRemaining: (json['estimated_days_remaining'] as num?)?.toInt(),
      lastCheckInDate: json['last_check_in_date']?.toString() ?? '',
      lastCheckInBalance:
          (json['last_check_in_balance'] as num?)?.toDouble() ?? 0,
    );
  }
}

const _rechargeThresholds = {
  'electricity': 15.0,
  'water': 2.0,
};

DateTime? _parseEstimateDate(String? value) {
  if (value == null || value.trim().isEmpty) return null;
  final raw = value.trim();
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw)) {
    final parts = raw.split('-').map(int.parse).toList();
    return DateTime.utc(parts[0], parts[1], parts[2]);
  }
  return DateTime.tryParse(raw);
}

/// Estimate remaining prepaid units between physical meter check-ins.
/// Mirrors backend/utils/meter_monitoring.estimate_balance.
BalanceEstimate estimateBalance({
  required double lastReading,
  required String lastReadingDate,
  double tokensBought = 0,
  double avgDailyUsage = 0,
  String readingType = 'electricity',
  DateTime? asOf,
}) {
  final checkIn = _parseEstimateDate(lastReadingDate) ?? DateTime.now().toUtc();
  final now = (asOf ?? DateTime.now()).toUtc();
  final daysPassed = now
      .difference(DateTime.utc(checkIn.year, checkIn.month, checkIn.day))
      .inDays
      .clamp(0, 99999);

  final usageRate = avgDailyUsage < 0 ? 0.0 : avgDailyUsage;
  final totalConsumed = double.parse((usageRate * daysPassed).toStringAsFixed(2));
  var currentEst = double.parse(
    (lastReading + tokensBought - totalConsumed).toStringAsFixed(2),
  );
  if (currentEst < 0) currentEst = 0;

  final threshold = _rechargeThresholds[readingType] ?? 15.0;
  final needsRecharge = currentEst <= threshold;
  final estimatedDaysRemaining =
      usageRate > 0 && currentEst > 0 ? (currentEst / usageRate).floor() : null;

  return BalanceEstimate(
    estimatedBalanceUnits: currentEst,
    daysSinceCheckIn: daysPassed,
    unitsConsumedSinceCheckIn: totalConsumed,
    tokensBoughtSinceCheckIn: double.parse(tokensBought.toStringAsFixed(2)),
    avgDailyUsage: double.parse(usageRate.toStringAsFixed(2)),
    needsRecharge: needsRecharge,
    rechargeThresholdUnits: threshold,
    estimatedDaysRemaining: estimatedDaysRemaining,
    lastCheckInDate:
        '${checkIn.year.toString().padLeft(4, '0')}-${checkIn.month.toString().padLeft(2, '0')}-${checkIn.day.toString().padLeft(2, '0')}',
    lastCheckInBalance: double.parse(lastReading.toStringAsFixed(2)),
  );
}

String unitLabelForProvider(String? providerCode) {
  return (providerCode ?? '').toLowerCase().contains('escom') ? 'kWh' : 'm³';
}

double effectiveBalanceFromMeter(Map<String, dynamic>? meter) {
  if (meter == null) return 0;
  final liveSync = meter['live_sync'] as Map<String, dynamic>?;
  if (liveSync?['has_live_balance'] == true && liveSync?['balance_units'] != null) {
    return (liveSync!['balance_units'] as num).toDouble();
  }
  final estimate = meter['balance_estimate'] as Map<String, dynamic>?;
  if (estimate?['estimated_balance_units'] != null) {
    return (estimate!['estimated_balance_units'] as num).toDouble();
  }
  return (meter['balance_units'] as num?)?.toDouble() ?? 0;
}
