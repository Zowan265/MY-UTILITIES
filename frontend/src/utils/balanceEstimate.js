const RECHARGE_THRESHOLDS = {
  electricity: 15,
  water: 2,
};

function parseEstimateDate(value) {
  if (!value) return null;
  const raw = String(value).trim();
  if (!raw) return null;
  if (/^\d{4}-\d{2}-\d{2}$/.test(raw)) {
    const [y, m, d] = raw.split("-").map(Number);
    return new Date(y, m - 1, d);
  }
  const parsed = new Date(raw);
  return Number.isNaN(parsed.getTime()) ? null : parsed;
}

/**
 * Estimate remaining prepaid units between physical meter check-ins.
 * Mirrors backend/utils/meter_monitoring.estimate_balance.
 */
export function estimateBalance({
  lastReading,
  lastReadingDate,
  tokensBought = 0,
  avgDailyUsage = 0,
  readingType = "electricity",
  asOf = new Date(),
}) {
  const checkIn = parseEstimateDate(lastReadingDate) || asOf;
  const now = asOf instanceof Date ? asOf : new Date(asOf);
  const msPerDay = 24 * 60 * 60 * 1000;
  const daysPassed = Math.max(
    0,
    Math.floor((Date.UTC(now.getFullYear(), now.getMonth(), now.getDate()) -
      Date.UTC(checkIn.getFullYear(), checkIn.getMonth(), checkIn.getDate())) / msPerDay)
  );

  const usageRate = Math.max(0, Number(avgDailyUsage) || 0);
  const totalConsumed = Math.round(usageRate * daysPassed * 100) / 100;
  let currentEst = Math.round(
    (Number(lastReading) || 0) + (Number(tokensBought) || 0) - totalConsumed,
    2
  );
  currentEst = Math.max(0, currentEst);

  const threshold = RECHARGE_THRESHOLDS[readingType] ?? 15;
  const needsRecharge = currentEst <= threshold;
  const estimatedDaysRemaining =
    usageRate > 0 && currentEst > 0 ? Math.floor(currentEst / usageRate) : null;

  return {
    estimated_balance_units: currentEst,
    days_since_check_in: daysPassed,
    units_consumed_since_check_in: totalConsumed,
    tokens_bought_since_check_in: Math.round((Number(tokensBought) || 0) * 100) / 100,
    avg_daily_usage: Math.round(usageRate * 100) / 100,
    needs_recharge: needsRecharge,
    recharge_threshold_units: threshold,
    estimated_days_remaining: estimatedDaysRemaining,
    last_check_in_date: checkIn.toISOString().slice(0, 10),
    last_check_in_balance: Math.round((Number(lastReading) || 0) * 100) / 100,
  };
}

export function unitLabel(providerCode) {
  return (providerCode || "").toLowerCase().includes("escom") ? "kWh" : "m³";
}

export function effectiveBalanceFromMeter(meter) {
  if (!meter) return 0;
  if (meter.live_sync?.has_live_balance && meter.live_sync.balance_units != null) {
    return meter.live_sync.balance_units;
  }
  return meter.balance_estimate?.estimated_balance_units ?? meter.balance_units ?? 0;
}
