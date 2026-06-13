import React, { useState, useEffect, useMemo } from "react";
import { motion, AnimatePresence } from "framer-motion";
import { toast } from "sonner";
import axios from "axios";
import { API_URL } from '../config';
import {
  Zap, Droplets, Gauge, Wallet, AlertTriangle, Bell,
  Plus, TrendingUp, Loader2, ChevronDown, RefreshCw, BatteryWarning
} from "lucide-react";
import { effectiveBalanceFromMeter, unitLabel } from "../utils/balanceEstimate";

const api = axios.create({ baseURL: API_URL });
api.interceptors.request.use((config) => {
  const token = localStorage.getItem("auth_token");
  if (token) config.headers.Authorization = `Bearer ${token}`;
  return config;
});

const UTILITY_TYPES = new Set(["electricity", "water"]);

function meterKey(meterNumber, providerCode) {
  return `${meterNumber}_${providerCode}`;
}

function buildMeterOptions(accounts, providers, monitoredMeters) {
  const utilityCodes = new Set(
    providers.filter((p) => UTILITY_TYPES.has(p.type)).map((p) => p.code)
  );
  const options = new Map();

  const add = (meterNumber, providerCode, label) => {
    if (!meterNumber || !providerCode || !utilityCodes.has(providerCode)) return;
    const key = meterKey(meterNumber, providerCode);
    if (!options.has(key)) {
      options.set(key, { meter_number: meterNumber, provider_code: providerCode, label: label || meterNumber });
    }
  };

  accounts.forEach((a) => add(a.account_number, a.provider_code, a.nickname || a.account_number));
  (monitoredMeters || []).forEach((m) => add(m.meter_number, m.provider_code, m.meter_number));

  return Array.from(options.values()).sort((a, b) => a.label.localeCompare(b.label));
}

function computeStatistics(historyData, period) {
  const readings = historyData?.history || [];
  const total_units_consumed = readings.reduce((sum, r) => sum + (r.units_used || 0), 0);
  const reading_count = readings.length;
  const days = period === "week" ? 7 : period === "month" ? 30 : 365;
  const average_daily_usage = days > 0 ? total_units_consumed / days : 0;
  return { total_units_consumed, average_daily_usage, reading_count };
}

export default function RealTimeMonitoringPage() {
  const [dashboard, setDashboard] = useState(null);
  const [providers, setProviders] = useState([]);
  const [savedAccounts, setSavedAccounts] = useState([]);
  const [loading, setLoading] = useState(true);
  const [selectingMeter, setSelectingMeter] = useState(false);
  const [selectedMeter, setSelectedMeter] = useState(null);
  const [meterHistory, setMeterHistory] = useState(null);
  const [historyPeriod, setHistoryPeriod] = useState("week");
  const [showAddAlert, setShowAddAlert] = useState(false);
  const [showCheckIn, setShowCheckIn] = useState(false);
  const [checkInForm, setCheckInForm] = useState({ current_balance: "", check_in_date: "" });
  const [checkInPrefill, setCheckInPrefill] = useState(null);
  const [loadingCheckInPrefill, setLoadingCheckInPrefill] = useState(false);
  const [useLiveBalance, setUseLiveBalance] = useState(false);
  const [submittingCheckIn, setSubmittingCheckIn] = useState(false);
  const [alertForm, setAlertForm] = useState({ alert_type: "low_balance", threshold: 50 });

  const meterOptions = useMemo(
    () => buildMeterOptions(savedAccounts, providers, dashboard?.meters),
    [savedAccounts, providers, dashboard?.meters]
  );

  const selectedMeterKey = selectedMeter
    ? meterKey(selectedMeter.meter_number, selectedMeter.provider_code)
    : "";

  useEffect(() => { fetchInitialData(); }, []);

  useEffect(() => {
    if (!selectedMeter) return undefined;
    const interval = setInterval(async () => {
      try {
        const data = await fetchDashboard();
        const key = meterKey(selectedMeter.meter_number, selectedMeter.provider_code);
        const updated = data?.meters?.find(
          (m) => meterKey(m.meter_number, m.provider_code) === key
        );
        if (updated) setSelectedMeter(updated);
        await fetchMeterHistory(selectedMeter, historyPeriod);
      } catch (error) {
        console.error("Monitoring refresh failed:", error);
      }
    }, 30000);
    return () => clearInterval(interval);
  }, [selectedMeter, historyPeriod]);

  const fetchInitialData = async () => {
    setLoading(true);
    try {
      const [dashboardRes, accountsRes, providersRes] = await Promise.all([
        api.get("/monitoring/dashboard"),
        api.get("/accounts"),
        api.get("/providers"),
      ]);
      setDashboard(dashboardRes.data);
      setSavedAccounts(accountsRes.data || []);
      setProviders(providersRes.data || []);
    } catch (error) {
      console.error("Failed to load monitoring data:", error);
      toast.error("Failed to load monitoring");
    } finally {
      setLoading(false);
    }
  };

  const fetchDashboard = async (syncLive = true) => {
    const response = await api.get("/monitoring/dashboard", {
      params: { sync_live: syncLive },
    });
    setDashboard(response.data);
    return response.data;
  };

  const syncMeterLive = async (meter, force = false) => {
    if (!meter) return null;
    try {
      const response = await api.post(
        `/monitoring/meters/${meter.meter_number}/sync`,
        null,
        { params: { provider_code: meter.provider_code, force } }
      );
      return response.data;
    } catch (error) {
      console.warn("PayChangu live sync skipped:", error?.response?.data?.detail || error.message);
      return null;
    }
  };

  const fetchMeterHistory = async (meter, period = historyPeriod) => {
    if (!meter) return;
    try {
      const response = await api.get(
        `/monitoring/meters/${meter.meter_number}/history?provider_code=${meter.provider_code}&period=${period}`
      );
      setMeterHistory({
        ...response.data,
        statistics: computeStatistics(response.data, period),
      });
    } catch (error) {
      console.error("Failed to load meter history:", error);
      setMeterHistory(null);
    }
  };

  const handleMeterSelect = async (key) => {
    if (!key) {
      setSelectedMeter(null);
      setMeterHistory(null);
      return;
    }

    const option = meterOptions.find((m) => meterKey(m.meter_number, m.provider_code) === key);
    if (!option) return;

    setSelectingMeter(true);
    try {
      const isMonitored = dashboard?.meters?.some(
        (m) => meterKey(m.meter_number, m.provider_code) === key
      );

      let data = dashboard;
      if (!isMonitored) {
        await api.post("/monitoring/meters/add", null, {
          params: { meter_number: option.meter_number, provider_code: option.provider_code },
        });
        data = await fetchDashboard();
        toast.success("Meter added for monitoring");
      }

      const meter =
        data?.meters?.find((m) => meterKey(m.meter_number, m.provider_code) === key) || option;

      await syncMeterLive(meter, true);
      const refreshed = await fetchDashboard(true);
      const updatedMeter =
        refreshed?.meters?.find((m) => meterKey(m.meter_number, m.provider_code) === key) || meter;

      setSelectedMeter(updatedMeter);
      await fetchMeterHistory(updatedMeter);

      const live = updatedMeter?.live_sync;
      if (live?.has_live_balance) {
        toast.success(`Live balance from PayChangu: ${live.balance_units} units`);
      } else if (live?.customer_name) {
        toast.success(`Meter verified: ${live.customer_name}`);
      }
    } catch (error) {
      console.error("Failed to select meter:", error);
      toast.error("Could not start monitoring this meter");
    } finally {
      setSelectingMeter(false);
    }
  };

  const createAlert = async () => {
    if (!selectedMeter) {
      toast.error("Select a meter first");
      return;
    }
    try {
      await api.post("/monitoring/alerts", {
        meter_number: selectedMeter.meter_number,
        ...alertForm
      });
      toast.success("Alert created successfully");
      setShowAddAlert(false);
      await fetchDashboard();
    } catch (error) {
      toast.error("Failed to create alert");
    }
  };

  const submitPhysicalCheckIn = async () => {
    if (!selectedMeter) {
      toast.error("Select a meter first");
      return;
    }
    const balance = parseFloat(checkInForm.current_balance);
    if (!useLiveBalance && (Number.isNaN(balance) || balance < 0)) {
      toast.error("Enter a valid meter balance");
      return;
    }

    setSubmittingCheckIn(true);
    try {
      const response = await api.post(
        `/monitoring/meters/${selectedMeter.meter_number}/check-in`,
        null,
        {
          params: {
            provider_code: selectedMeter.provider_code,
            current_balance: useLiveBalance
              ? (checkInPrefill?.paychangu_balance_units ?? balance)
              : balance,
            use_live_balance: useLiveBalance,
            link_live: true,
            ...(checkInForm.check_in_date
              ? { check_in_date: checkInForm.check_in_date }
              : {}),
          },
        }
      );
      const variance = response.data?.check_in?.balance_variance;
      if (useLiveBalance) {
        toast.success("Check-in saved using PayChangu live balance");
      } else if (variance != null && Math.abs(variance) > 1) {
        toast.success(
          `Check-in saved. PayChangu shows ${Math.abs(variance).toFixed(1)} ${unitLabel(selectedMeter.provider_code)} ${variance > 0 ? "lower" : "higher"}`
        );
      } else {
        toast.success("Physical check-in saved — linked with PayChangu");
      }
      setShowCheckIn(false);
      setCheckInForm({ current_balance: "", check_in_date: "" });
      setCheckInPrefill(null);
      setUseLiveBalance(false);
      const refreshed = await fetchDashboard(true);
      const key = meterKey(selectedMeter.meter_number, selectedMeter.provider_code);
      const updated = refreshed?.meters?.find(
        (m) => meterKey(m.meter_number, m.provider_code) === key
      );
      if (updated) setSelectedMeter(updated);
    } catch (error) {
      const detail = error?.response?.data?.detail;
      const message = typeof detail === "string"
        ? detail
        : Array.isArray(detail)
          ? detail.map((d) => d?.msg).filter(Boolean).join(", ")
          : null;
      toast.error(message || "Failed to save check-in");
    } finally {
      setSubmittingCheckIn(false);
    }
  };

  const openCheckInDialog = async () => {
    if (!selectedMeter) return;
    setShowCheckIn(true);
    setUseLiveBalance(false);
    setLoadingCheckInPrefill(true);
    setCheckInPrefill(null);
    try {
      const response = await api.get(
        `/monitoring/meters/${selectedMeter.meter_number}/check-in/prefill`,
        { params: { provider_code: selectedMeter.provider_code } }
      );
      const prefill = response.data;
      setCheckInPrefill(prefill);
      if (prefill?.paychangu_available && prefill.paychangu_balance_units != null) {
        setCheckInForm((prev) => ({
          ...prev,
          current_balance: String(prefill.paychangu_balance_units),
        }));
      }
    } catch (error) {
      console.warn("PayChangu prefill unavailable:", error);
    } finally {
      setLoadingCheckInPrefill(false);
    }
  };

  if (loading) {
    return (
      <div className="flex items-center justify-center py-20">
        <Loader2 className="w-8 h-8 animate-spin text-emerald-500" />
      </div>
    );
  }

  return (
    <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} className="space-y-6" data-testid="monitoring-dashboard">
      <div>
        <h1 className="text-2xl font-bold">Real-Time Monitoring</h1>
        <p className="text-muted-foreground">Choose a meter to track usage, balance, and alerts</p>
      </div>

      {/* Meter selector */}
      <div className="bg-card border border-border/50 rounded-xl p-4">
        <label htmlFor="monitor-meter-select" className="block text-sm font-medium mb-2">
          Meter to monitor
        </label>
        <div className="relative">
          <select
            id="monitor-meter-select"
            value={selectedMeterKey}
            onChange={(e) => handleMeterSelect(e.target.value)}
            disabled={selectingMeter || meterOptions.length === 0}
            className="w-full appearance-none p-3 pr-10 bg-background border border-border/50 rounded-lg focus:ring-2 focus:ring-emerald-500/50 focus:border-emerald-500"
            data-testid="monitor-meter-select"
          >
            <option value="">
              {meterOptions.length === 0 ? "No meters available — save a meter in Buy Token first" : "Select a meter…"}
            </option>
            {meterOptions.map((m) => {
              const key = meterKey(m.meter_number, m.provider_code);
              return (
                <option key={key} value={key}>
                  {m.label} ({m.provider_code})
                </option>
              );
            })}
          </select>
          <ChevronDown className="absolute right-3 top-1/2 -translate-y-1/2 w-5 h-5 text-muted-foreground pointer-events-none" />
        </div>
        {selectingMeter && (
          <p className="text-xs text-muted-foreground mt-2 flex items-center gap-2">
            <Loader2 className="w-3 h-3 animate-spin" /> Setting up monitoring…
          </p>
        )}
      </div>

      {/* Summary Cards */}
      <div className="grid grid-cols-1 md:grid-cols-4 gap-4">
        <div className="bg-card border border-border/50 rounded-xl p-4">
          <div className="flex items-center gap-3">
            <div className="p-2 rounded-lg bg-emerald-500/10">
              <Gauge className="w-5 h-5 text-emerald-500" />
            </div>
            <div>
              <p className="text-sm text-muted-foreground">Monitored Meters</p>
              <p className="text-xl font-bold">{dashboard?.summary?.total_meters || 0}</p>
            </div>
          </div>
        </div>
        <div className="bg-card border border-border/50 rounded-xl p-4">
          <div className="flex items-center gap-3">
            <div className="p-2 rounded-lg bg-blue-500/10">
              <Wallet className="w-5 h-5 text-blue-500" />
            </div>
            <div>
              <p className="text-sm text-muted-foreground">Total Balance (units)</p>
              <p className="text-xl font-bold">{(dashboard?.summary?.total_balance_units || 0).toLocaleString()}</p>
            </div>
          </div>
        </div>
        <div className="bg-card border border-border/50 rounded-xl p-4">
          <div className="flex items-center gap-3">
            <div className="p-2 rounded-lg bg-orange-500/10">
              <AlertTriangle className="w-5 h-5 text-orange-500" />
            </div>
            <div>
              <p className="text-sm text-muted-foreground">Low Balance</p>
              <p className="text-xl font-bold">{dashboard?.summary?.low_balance_count || 0}</p>
            </div>
          </div>
        </div>
        <div className="bg-card border border-border/50 rounded-xl p-4">
          <div className="flex items-center gap-3">
            <div className="p-2 rounded-lg bg-purple-500/10">
              <Bell className="w-5 h-5 text-purple-500" />
            </div>
            <div>
              <p className="text-sm text-muted-foreground">Active Alerts</p>
              <p className="text-xl font-bold">{dashboard?.alerts?.length || 0}</p>
            </div>
          </div>
        </div>
      </div>

      {/* Meter details */}
      <div className="space-y-4">
        {selectedMeter ? (
          <>
            <div className="bg-card border border-border/50 rounded-xl p-4">
              <div className="flex items-center gap-3 mb-4">
                <div className={`p-2 rounded-lg ${selectedMeter.provider_code?.toLowerCase().includes("escom") ? "bg-yellow-500/10" : "bg-blue-500/10"}`}>
                  {selectedMeter.provider_code?.toLowerCase().includes("escom")
                    ? <Zap className="w-5 h-5 text-yellow-500" />
                    : <Droplets className="w-5 h-5 text-blue-500" />}
                </div>
                <div>
                  <p className="font-semibold">{selectedMeter.meter_number}</p>
                  <p className="text-sm text-muted-foreground">{selectedMeter.provider_code}</p>
                </div>
                <div className="ml-auto text-right text-sm">
                  <p className="text-muted-foreground">Live balance</p>
                  <p className="text-xl font-bold text-emerald-500">
                    {effectiveBalanceFromMeter(selectedMeter).toFixed(1)} {unitLabel(selectedMeter.provider_code)}
                  </p>
                  {selectedMeter.balance_source === "paychangu_live" && (
                    <p className="text-xs text-emerald-500">Live via PayChangu</p>
                  )}
                  {selectedMeter.balance_source === "estimated" && (
                    <p className="text-xs text-blue-500">Estimated from usage</p>
                  )}
                  {selectedMeter.balance_estimate?.needs_recharge && (
                    <p className="text-xs text-orange-500 flex items-center justify-end gap-1 mt-1">
                      <BatteryWarning className="w-3 h-3" /> Top up soon
                    </p>
                  )}
                  {selectedMeter.live_sync?.synced_at && (
                    <p className="text-xs text-muted-foreground">
                      Synced {new Date(selectedMeter.live_sync.synced_at).toLocaleTimeString()}
                    </p>
                  )}
                </div>
              </div>

              {selectedMeter.balance_estimate && (
                <div className="grid grid-cols-2 md:grid-cols-4 gap-3 mb-4 p-3 bg-muted/20 rounded-lg">
                  <div>
                    <p className="text-xs text-muted-foreground">Last check-in</p>
                    <p className="text-sm font-medium">
                      {selectedMeter.balance_estimate.last_check_in_balance?.toFixed(1)} {unitLabel(selectedMeter.provider_code)}
                    </p>
                    <p className="text-xs text-muted-foreground">
                      {selectedMeter.balance_estimate.last_check_in_date}
                    </p>
                  </div>
                  <div>
                    <p className="text-xs text-muted-foreground">Days since check-in</p>
                    <p className="text-sm font-medium">{selectedMeter.balance_estimate.days_since_check_in}</p>
                  </div>
                  <div>
                    <p className="text-xs text-muted-foreground">Tokens bought since</p>
                    <p className="text-sm font-medium">
                      {selectedMeter.balance_estimate.tokens_bought_since_check_in?.toFixed(1)} {unitLabel(selectedMeter.provider_code)}
                    </p>
                  </div>
                  <div>
                    <p className="text-xs text-muted-foreground">Est. days left</p>
                    <p className="text-sm font-medium">
                      {selectedMeter.balance_estimate.estimated_days_remaining ?? "—"}
                    </p>
                  </div>
                </div>
              )}

              <div className="flex justify-end mb-4">
                <button
                  onClick={openCheckInDialog}
                  className="flex items-center gap-1 text-sm text-emerald-500 hover:text-emerald-400"
                >
                  <RefreshCw className="w-4 h-4" /> Update physical reading
                </button>
              </div>

              <div className="flex justify-between items-center mb-4">
                <h2 className="font-semibold">Usage Statistics</h2>
                <div className="flex gap-2">
                  {["week", "month", "year"].map((period) => (
                    <button
                      key={period}
                      onClick={() => {
                        setHistoryPeriod(period);
                        fetchMeterHistory(selectedMeter, period);
                      }}
                      className={`px-3 py-1 text-sm rounded-lg transition-all ${historyPeriod === period ? "bg-emerald-500 text-white" : "bg-muted hover:bg-muted/80"}`}
                    >
                      {period.charAt(0).toUpperCase() + period.slice(1)}
                    </button>
                  ))}
                </div>
              </div>
              <div className="grid grid-cols-3 gap-4">
                <div className="text-center p-3 bg-muted/30 rounded-lg">
                  <p className="text-2xl font-bold text-emerald-500">{meterHistory?.statistics?.total_units_consumed?.toFixed(1) || 0}</p>
                  <p className="text-xs text-muted-foreground">Units Consumed</p>
                </div>
                <div className="text-center p-3 bg-muted/30 rounded-lg">
                  <p className="text-2xl font-bold text-blue-500">{meterHistory?.statistics?.average_daily_usage?.toFixed(1) || 0}</p>
                  <p className="text-xs text-muted-foreground">Daily Average</p>
                </div>
                <div className="text-center p-3 bg-muted/30 rounded-lg">
                  <p className="text-2xl font-bold text-purple-500">{meterHistory?.statistics?.reading_count || 0}</p>
                  <p className="text-xs text-muted-foreground">Readings</p>
                </div>
              </div>
            </div>

            <div className="bg-card border border-border/50 rounded-xl p-4">
              <div className="flex justify-between items-center mb-4">
                <h2 className="font-semibold">Alerts</h2>
                <button onClick={() => setShowAddAlert(true)} className="flex items-center gap-1 text-sm text-emerald-500 hover:text-emerald-400">
                  <Plus className="w-4 h-4" /> Add Alert
                </button>
              </div>
              {dashboard?.alerts?.filter((a) => a.meter_number === selectedMeter.meter_number).length === 0 ? (
                <p className="text-muted-foreground text-sm">No alerts configured for this meter</p>
              ) : (
                <div className="space-y-2">
                  {dashboard?.alerts?.filter((a) => a.meter_number === selectedMeter.meter_number).map((alert) => (
                    <div key={alert.id} className="flex items-center justify-between p-2 bg-muted/30 rounded-lg">
                      <div className="flex items-center gap-2">
                        {alert.alert_type === "low_balance" ? <AlertTriangle className="w-4 h-4 text-orange-500" /> : <TrendingUp className="w-4 h-4 text-red-500" />}
                        <span className="text-sm">{alert.alert_type === "low_balance" ? "Low Balance" : "High Usage"} Alert</span>
                      </div>
                      <span className="text-sm text-muted-foreground">Threshold: {alert.threshold}</span>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </>
        ) : (
          <div className="bg-card border border-border/50 rounded-xl p-8 text-center">
            <Gauge className="w-12 h-12 text-muted-foreground mx-auto mb-4" />
            <p className="text-muted-foreground">Select a meter above to view usage and alerts</p>
          </div>
        )}
      </div>

      <AnimatePresence>
        {showCheckIn && (
          <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }} className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
            <motion.div initial={{ scale: 0.9 }} animate={{ scale: 1 }} exit={{ scale: 0.9 }} className="bg-card border border-border/50 rounded-xl p-6 max-w-md w-full">
              <h3 className="text-lg font-semibold mb-2">Physical meter check-in</h3>
              <p className="text-sm text-muted-foreground mb-4">
                Enter the units shown on your meter, or use the PayChangu live balance when available.
              </p>
              {loadingCheckInPrefill && (
                <p className="text-xs text-muted-foreground mb-3 flex items-center gap-2">
                  <Loader2 className="w-3 h-3 animate-spin" /> Fetching PayChangu live balance…
                </p>
              )}
              {checkInPrefill?.paychangu_available && (
                <div className="mb-4 p-3 rounded-lg bg-emerald-500/10 border border-emerald-500/20">
                  <p className="text-sm font-medium text-emerald-600">
                    PayChangu live: {checkInPrefill.paychangu_balance_units?.toFixed(1)} {unitLabel(selectedMeter?.provider_code)}
                  </p>
                  {checkInPrefill.customer_name && (
                    <p className="text-xs text-muted-foreground mt-1">{checkInPrefill.customer_name}</p>
                  )}
                  <button
                    type="button"
                    onClick={() => {
                      setUseLiveBalance(true);
                      setCheckInForm((prev) => ({
                        ...prev,
                        current_balance: String(checkInPrefill.paychangu_balance_units ?? ""),
                      }));
                    }}
                    className={`mt-2 text-xs font-semibold px-3 py-1.5 rounded-lg ${useLiveBalance ? "bg-emerald-500 text-white" : "bg-emerald-500/20 text-emerald-600"}`}
                  >
                    {useLiveBalance ? "Using PayChangu balance" : "Use PayChangu balance"}
                  </button>
                </div>
              )}
              {checkInPrefill?.supports_live_sync && !checkInPrefill?.paychangu_available && !loadingCheckInPrefill && (
                <p className="text-xs text-muted-foreground mb-3">
                  PayChangu live balance not available — enter your meter reading manually.
                </p>
              )}
              <div className="space-y-4">
                <div>
                  <label className="block text-sm font-medium mb-1">
                    Current balance ({unitLabel(selectedMeter?.provider_code)})
                  </label>
                  <input
                    type="number"
                    min="0"
                    step="0.1"
                    value={checkInForm.current_balance}
                    onChange={(e) => {
                      setUseLiveBalance(false);
                      setCheckInForm({ ...checkInForm, current_balance: e.target.value });
                    }}
                    disabled={useLiveBalance}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg disabled:opacity-60"
                    placeholder="e.g. 50"
                  />
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">Check-in date (optional)</label>
                  <input
                    type="date"
                    value={checkInForm.check_in_date}
                    onChange={(e) => setCheckInForm({ ...checkInForm, check_in_date: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg"
                  />
                </div>
              </div>
              <div className="flex gap-2 mt-6">
                <button onClick={() => setShowCheckIn(false)} className="flex-1 py-2 bg-muted rounded-lg hover:bg-muted/80 transition-all">Cancel</button>
                <button
                  onClick={submitPhysicalCheckIn}
                  disabled={submittingCheckIn}
                  className="flex-1 py-2 bg-emerald-500 text-white rounded-lg hover:bg-emerald-600 transition-all disabled:opacity-50"
                >
                  {submittingCheckIn ? "Saving…" : "Save check-in"}
                </button>
              </div>
            </motion.div>
          </motion.div>
        )}
        {showAddAlert && (
          <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }} className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
            <motion.div initial={{ scale: 0.9 }} animate={{ scale: 1 }} exit={{ scale: 0.9 }} className="bg-card border border-border/50 rounded-xl p-6 max-w-md w-full">
              <h3 className="text-lg font-semibold mb-4">Create Alert</h3>
              <div className="space-y-4">
                <div>
                  <label className="block text-sm font-medium mb-1">Alert Type</label>
                  <select value={alertForm.alert_type} onChange={(e) => setAlertForm({ ...alertForm, alert_type: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg">
                    <option value="low_balance">Low Balance</option>
                    <option value="high_usage">High Usage</option>
                  </select>
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">Threshold (units)</label>
                  <input type="number" value={alertForm.threshold} onChange={(e) => setAlertForm({ ...alertForm, threshold: parseFloat(e.target.value) })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg" />
                </div>
              </div>
              <div className="flex gap-2 mt-6">
                <button onClick={() => setShowAddAlert(false)} className="flex-1 py-2 bg-muted rounded-lg hover:bg-muted/80 transition-all">Cancel</button>
                <button onClick={createAlert} className="flex-1 py-2 bg-emerald-500 text-white rounded-lg hover:bg-emerald-600 transition-all">Create Alert</button>
              </div>
            </motion.div>
          </motion.div>
        )}
      </AnimatePresence>
    </motion.div>
  );
}
