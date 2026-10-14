import React, { useState, useEffect } from "react";
import { useNavigate } from "react-router-dom";
import { motion } from "framer-motion";
import { toast } from "sonner";
import axios from "axios";
import { API_URL, BACKEND_URL } from '../config';
import { ErrorState } from '../components/ErrorState';
import { classifyError } from '../lib/apiError';
import { buyLabel, buyPath, isLowBalanceMeter } from '../lib/buyShortcut';
import {
  Zap, Droplets, Gauge, Activity, BarChart3, TrendingUp,
  ArrowUpRight, ArrowDownRight, Calendar, PieChart, Info,
  Lightbulb, Check, AlertTriangle
} from "lucide-react";

const api = axios.create({ baseURL: API_URL });
api.interceptors.request.use((config) => {
  const token = localStorage.getItem("auth_token");
  if (token) config.headers.Authorization = `Bearer ${token}`;
  return config;
});

// Transaction Item Component (simplified for meter dashboard)
const TransactionItem = ({ transaction, compact = false }) => {
  const getStatusColor = (status) => {
    if (status === "completed") return "text-emerald-500";
    if (status === "pending") return "text-amber-500";
    return "text-red-500";
  };

  return (
    <div className={`flex items-center justify-between ${compact ? "py-2" : "p-3"} border-b border-border/30 last:border-0`}>
      <div className="flex items-center gap-3">
        <div className={`w-8 h-8 rounded-lg flex items-center justify-center ${
          transaction.provider_code === "ESCOM" ? "bg-yellow-500/20" : "bg-cyan-500/20"
        }`}>
          {transaction.provider_code === "ESCOM" 
            ? <Zap className="w-4 h-4 text-yellow-500" />
            : <Droplets className="w-4 h-4 text-cyan-500" />
          }
        </div>
        <div>
          <p className="font-medium text-sm">{transaction.provider_code}</p>
          <p className="text-xs text-muted-foreground">{new Date(transaction.created_at).toLocaleDateString()}</p>
        </div>
      </div>
      <div className="text-right">
        <p className="font-semibold">MWK {transaction.amount?.toLocaleString()}</p>
        <p className={`text-xs ${getStatusColor(transaction.status)}`}>{transaction.status}</p>
      </div>
    </div>
  );
};

export default function MeterDashboardPage() {
  const [meters, setMeters] = useState([]);
  const [selectedMeter, setSelectedMeter] = useState(null);
  const [meterData, setMeterData] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState(null);
  const [detailLoading, setDetailLoading] = useState(false);
  const [detailError, setDetailError] = useState(null);
  const [liveMeter, setLiveMeter] = useState(null);
  const navigate = useNavigate();

  useEffect(() => { fetchMeters(); }, []);

  const fetchMeters = async () => {
    setLoading(true);
    setError(null);
    try {
      const response = await api.get("/meters/list");
      setMeters(response.data.meters || []);
      if (response.data.meters?.length > 0) {
        loadMeterDetails(response.data.meters[0]);
      }
    } catch (err) {
      console.error("Failed to load meters:", err);
      setError(classifyError(err));
    } finally {
      setLoading(false);
    }
  };

  const loadMeterDetails = async (meter) => {
    setSelectedMeter(meter);
    setDetailLoading(true);
    setDetailError(null);
    setLiveMeter(null);
    try {
      const [response, liveRes] = await Promise.all([
        api.get(`/meters/dashboard/${meter.account_number}`),
        api.get("/monitoring/meters/live").catch(() => null),
      ]);
      setMeterData(response.data);
      const match = (liveRes?.data?.meters || []).find((row) =>
        row.meter_number === meter.account_number &&
        (!meter.provider_code || row.provider_code === meter.provider_code)
      );
      setLiveMeter(match || null);
    } catch (err) {
      const classified = classifyError(err);
      setDetailError(classified);
      toast.error(classified.message);
    } finally {
      setDetailLoading(false);
    }
  };

  const getProviderIcon = (code) => {
    if (code === "ESCOM") return <Zap className="w-5 h-5 text-yellow-500" />;
    return <Droplets className="w-5 h-5 text-cyan-500" />;
  };

  const getProviderColor = (code) => {
    if (code === "ESCOM") return "bg-yellow-500/20";
    return "bg-cyan-500/20";
  };

  if (loading) {
    return (
      <div className="space-y-6">
        <div className="h-8 w-48 loading-shimmer rounded" />
        <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
          {[1, 2, 3].map(i => <div key={i} className="h-32 loading-shimmer rounded-xl" />)}
        </div>
      </div>
    );
  }

  if (error) {
    return <ErrorState error={error} onRetry={fetchMeters} />;
  }

  if (meters.length === 0) {
    return (
      <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="space-y-6">
        <h1 className="text-2xl font-bold flex items-center gap-2">
          <Gauge className="w-6 h-6 text-primary" /> Meter Monitor
        </h1>
        <div className="text-center py-16 bg-card border border-border/50 rounded-2xl">
          <Gauge className="w-16 h-16 mx-auto mb-4 text-muted-foreground/50" />
          <h3 className="text-lg font-semibold mb-2">No Meters Found</h3>
          <p className="text-muted-foreground mb-4">Start purchasing electricity or water tokens to track your usage</p>
          <button onClick={() => navigate("/buy")} className="px-6 py-3 bg-primary text-primary-foreground rounded-xl font-medium hover:bg-primary/90 transition-all" data-testid="buy-tokens-btn">
            Pay Bill
          </button>
        </div>
      </motion.div>
    );
  }

  return (
    <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="space-y-6" data-testid="meter-dashboard-page">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-bold flex items-center gap-2">
            <Gauge className="w-6 h-6 text-primary" /> Meter Monitor
          </h1>
          <p className="text-muted-foreground">Track your utility consumption and costs</p>
        </div>
      </div>

      {/* Meter Selector */}
      <div className="flex flex-wrap gap-3">
        {meters.map((meter) => (
          <button key={meter.account_number} onClick={() => loadMeterDetails(meter)}
            className={`flex items-center gap-3 px-4 py-3 rounded-xl border transition-all ${
              selectedMeter?.account_number === meter.account_number
                ? "bg-primary/10 border-primary text-primary"
                : "bg-card border-border hover:border-primary/50"
            }`} data-testid={`meter-select-${meter.account_number}`}>
            <div className={`w-10 h-10 rounded-lg flex items-center justify-center ${getProviderColor(meter.provider_code)}`}>
              {getProviderIcon(meter.provider_code)}
            </div>
            <div className="text-left">
              <p className="font-medium">{meter.nickname || meter.account_number}</p>
              <p className="text-xs text-muted-foreground">{meter.provider_code}</p>
            </div>
          </button>
        ))}
      </div>

      {detailLoading ? (
        <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
          {[1, 2, 3].map(i => <div key={i} className="h-32 loading-shimmer rounded-xl" />)}
        </div>
      ) : meterData ? (
        <>
          {liveMeter && isLowBalanceMeter(liveMeter) && (
            <div className="flex flex-wrap items-center justify-between gap-3 p-4 rounded-xl border border-orange-500/40 bg-orange-500/10" data-testid="low-balance-warning">
              <p className="text-sm flex items-center gap-2">
                <AlertTriangle className="w-4 h-4 text-orange-500 shrink-0" />
                {liveMeter.meter_mode === "postpaid"
                  ? "Low balance — pay this bill before it lapses."
                  : "Low balance — top up before the units run out."}
              </p>
              <button
                type="button"
                onClick={() => navigate(buyPath(liveMeter))}
                className="px-3 py-2 text-sm font-medium rounded-lg bg-orange-500 text-white hover:bg-orange-600"
                data-testid="buy-units-btn"
              >
                {buyLabel(liveMeter)}
              </button>
            </div>
          )}

          {/* Summary Cards */}
          <div className="grid grid-cols-1 md:grid-cols-4 gap-4">
            <div className="bg-card border border-border/50 rounded-xl p-6">
              <div className="flex items-center gap-4">
                <div className={`w-12 h-12 rounded-xl flex items-center justify-center ${getProviderColor(meterData.meter.provider_code)}`}>
                  {getProviderIcon(meterData.meter.provider_code)}
                </div>
                <div>
                  <p className="text-muted-foreground text-sm">Total Spent</p>
                  <p className="text-2xl font-bold">MWK {meterData.summary.total_spent.toLocaleString()}</p>
                </div>
              </div>
            </div>

            <div className="bg-card border border-border/50 rounded-xl p-6">
              <div className="flex items-center gap-4">
                <div className="w-12 h-12 bg-emerald-500/20 rounded-xl flex items-center justify-center">
                  <Activity className="w-6 h-6 text-emerald-500" />
                </div>
                <div>
                  <p className="text-muted-foreground text-sm">Total Units</p>
                  <p className="text-2xl font-bold">{meterData.summary.total_units.toLocaleString()} {meterData.summary.unit_label}</p>
                </div>
              </div>
            </div>

            <div className="bg-card border border-border/50 rounded-xl p-6">
              <div className="flex items-center gap-4">
                <div className="w-12 h-12 bg-blue-500/20 rounded-xl flex items-center justify-center">
                  <BarChart3 className="w-6 h-6 text-blue-500" />
                </div>
                <div>
                  <p className="text-muted-foreground text-sm">Avg Purchase</p>
                  <p className="text-2xl font-bold">MWK {meterData.summary.average_purchase.toLocaleString()}</p>
                </div>
              </div>
            </div>

            <div className="bg-card border border-border/50 rounded-xl p-6">
              <div className="flex items-center gap-4">
                <div className={`w-12 h-12 rounded-xl flex items-center justify-center ${
                  meterData.trend.direction === "up" ? "bg-red-500/20" : 
                  meterData.trend.direction === "down" ? "bg-emerald-500/20" : "bg-gray-500/20"
                }`}>
                  {meterData.trend.direction === "up" ? (
                    <ArrowUpRight className="w-6 h-6 text-red-500" />
                  ) : meterData.trend.direction === "down" ? (
                    <ArrowDownRight className="w-6 h-6 text-emerald-500" />
                  ) : (
                    <TrendingUp className="w-6 h-6 text-gray-500" />
                  )}
                </div>
                <div>
                  <p className="text-muted-foreground text-sm">Trend</p>
                  <p className={`text-2xl font-bold ${
                    meterData.trend.direction === "up" ? "text-red-500" : 
                    meterData.trend.direction === "down" ? "text-emerald-500" : ""
                  }`}>
                    {meterData.trend.percentage > 0 ? "+" : ""}{meterData.trend.percentage}%
                  </p>
                </div>
              </div>
            </div>
          </div>

          {/* Main Content Grid */}
          <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
            {/* Monthly Usage Chart */}
            <div className="lg:col-span-2 bg-card border border-border/50 rounded-xl p-6">
              <h3 className="font-semibold mb-4 flex items-center gap-2">
                <Calendar className="w-5 h-5 text-primary" /> Monthly History
              </h3>
              {meterData.monthly_history.length > 0 ? (
                <div className="space-y-3">
                  {meterData.monthly_history.map((month, idx) => {
                    const maxAmount = Math.max(...meterData.monthly_history.map(m => m.amount));
                    const percentage = (month.amount / maxAmount) * 100;
                    return (
                      <div key={idx} className="space-y-1">
                        <div className="flex justify-between text-sm">
                          <span className="text-muted-foreground">{month.month}</span>
                          <span className="font-medium">MWK {month.amount.toLocaleString()}</span>
                        </div>
                        <div className="h-3 bg-muted rounded-full overflow-hidden">
                          <motion.div initial={{ width: 0 }} animate={{ width: `${percentage}%` }} transition={{ delay: idx * 0.05 }}
                            className={`h-full rounded-full ${
                              meterData.meter.provider_code === "ESCOM" ? "bg-yellow-500" : "bg-cyan-500"
                            }`} />
                        </div>
                        <div className="flex justify-between text-xs text-muted-foreground">
                          <span>{month.units.toFixed(1)} {meterData.summary.unit_label}</span>
                          <span>{month.purchases} purchase{month.purchases !== 1 ? "s" : ""}</span>
                        </div>
                      </div>
                    );
                  })}
                </div>
              ) : (
                <p className="text-muted-foreground text-center py-8">No history data available</p>
              )}
            </div>

            {/* Postpaid Comparison */}
            <div className="space-y-6">
              <div className="bg-gradient-to-br from-primary/20 to-[#99E1D9]/20 border border-primary/30 rounded-xl p-6">
                <h3 className="font-semibold mb-4 flex items-center gap-2">
                  <PieChart className="w-5 h-5 text-primary" /> Postpaid vs Prepaid
                </h3>
                <div className="space-y-4">
                  <div>
                    <p className="text-sm text-muted-foreground">If you were on postpaid</p>
                    <p className="text-2xl font-bold text-orange-400">MWK {meterData.postpaid_comparison.estimated_monthly_bill.toLocaleString()}/mo</p>
                  </div>
                  <div>
                    <p className="text-sm text-muted-foreground">Your prepaid average</p>
                    <p className="text-2xl font-bold text-emerald-400">MWK {meterData.postpaid_comparison.prepaid_monthly_avg.toLocaleString()}/mo</p>
                  </div>
                  {meterData.postpaid_comparison.savings_with_prepaid > 0 && (
                    <div className="pt-4 border-t border-primary/30">
                      <p className="text-sm text-emerald-400 flex items-center gap-1">
                        <Check className="w-4 h-4" /> You save approximately
                      </p>
                      <p className="text-xl font-bold text-emerald-400">
                        MWK {meterData.postpaid_comparison.savings_with_prepaid.toLocaleString()}/month
                      </p>
                    </div>
                  )}
                </div>
                <p className="mt-4 text-xs text-muted-foreground">
                  <Info className="w-3 h-3 inline mr-1" />
                  {meterData.postpaid_comparison.note}
                </p>
              </div>

              {/* Rate Tiers */}
              <div className="bg-card border border-border/50 rounded-xl p-6">
                <h3 className="font-semibold mb-4 flex items-center gap-2">
                  <BarChart3 className="w-5 h-5 text-blue-500" /> Rate Tiers
                </h3>
                <div className="space-y-2">
                  {meterData.rates.tiers.map((tier, idx) => (
                    <div key={idx} className="flex justify-between text-sm py-2 border-b border-border/30 last:border-0">
                      <span className="text-muted-foreground">{tier.label}</span>
                      <span className="font-medium">MWK {tier.rate}/{meterData.summary.unit_label}</span>
                    </div>
                  ))}
                  <div className="flex justify-between text-sm pt-2">
                    <span className="text-muted-foreground">Fixed Charge (Postpaid)</span>
                    <span className="font-medium">MWK {meterData.rates.fixed_charge.toLocaleString()}</span>
                  </div>
                </div>
              </div>
            </div>
          </div>

          {/* Tips Section */}
          <div className="bg-card border border-border/50 rounded-xl p-6">
            <h3 className="font-semibold mb-4 flex items-center gap-2">
              <Lightbulb className="w-5 h-5 text-yellow-500" /> Energy Saving Tips
            </h3>
            <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
              {meterData.tips.map((tip, idx) => (
                <div key={idx} className="flex items-start gap-3 p-3 bg-muted/30 rounded-lg">
                  <div className="w-6 h-6 bg-yellow-500/20 rounded-full flex items-center justify-center flex-shrink-0 mt-0.5">
                    <span className="text-xs font-bold text-yellow-500">{idx + 1}</span>
                  </div>
                  <p className="text-sm">{tip}</p>
                </div>
              ))}
            </div>
          </div>

          {/* Recent Transactions */}
          <div className="bg-card border border-border/50 rounded-xl p-6">
            <div className="flex items-center justify-between mb-4">
              <h3 className="font-semibold">Recent Purchases</h3>
              <button onClick={() => navigate("/history")} className="text-sm text-primary hover:underline">View All</button>
            </div>
            <div className="space-y-3">
              {meterData.recent_transactions.map((tx) => (
                <TransactionItem key={tx.id} transaction={tx} compact />
              ))}
            </div>
          </div>
        </>
      ) : detailError ? (
        <ErrorState error={detailError} onRetry={() => loadMeterDetails(selectedMeter)} />
      ) : (
        <div className="text-center py-12">
          <AlertTriangle className="w-12 h-12 mx-auto mb-4 text-muted-foreground/50" />
          <p className="text-muted-foreground">Select a meter to view details</p>
        </div>
      )}
    </motion.div>
  );
}