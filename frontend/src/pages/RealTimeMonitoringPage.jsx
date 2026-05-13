import React, { useState, useEffect } from "react";
import { motion, AnimatePresence } from "framer-motion";
import { toast } from "sonner";
import axios from "axios";
import {
  Zap, Droplets, Gauge, Wallet, AlertTriangle, Bell,
  Plus, TrendingUp, Loader2, X
} from "lucide-react";

const API_URL = process.env.REACT_APP_BACKEND_URL;
const api = axios.create({ baseURL: API_URL });
api.interceptors.request.use((config) => {
  const token = localStorage.getItem("token");
  if (token) config.headers.Authorization = `Bearer ${token}`;
  return config;
});

export default function RealTimeMonitoringPage() {
  const [dashboard, setDashboard] = useState(null);
  const [loading, setLoading] = useState(true);
  const [selectedMeter, setSelectedMeter] = useState(null);
  const [meterHistory, setMeterHistory] = useState(null);
  const [historyPeriod, setHistoryPeriod] = useState("week");
  const [showAddAlert, setShowAddAlert] = useState(false);
  const [alertForm, setAlertForm] = useState({ alert_type: "low_balance", threshold: 50 });

  useEffect(() => { fetchDashboard(); }, []);

  const fetchDashboard = async () => {
    try {
      const response = await api.get("/api/monitoring/dashboard");
      setDashboard(response.data);
      if (response.data.meters?.length > 0) {
        setSelectedMeter(response.data.meters[0]);
        fetchMeterHistory(response.data.meters[0]);
      }
    } catch (error) {
      console.error("Failed to load monitoring dashboard:", error);
    } finally {
      setLoading(false);
    }
  };

  const fetchMeterHistory = async (meter) => {
    try {
      const response = await api.get(`/api/monitoring/meters/${meter.meter_number}/history?provider_code=${meter.provider_code}&period=${historyPeriod}`);
      setMeterHistory(response.data);
    } catch (error) {
      console.error("Failed to load meter history:", error);
    }
  };

  const createAlert = async () => {
    try {
      await api.post("/api/monitoring/alerts", {
        meter_number: selectedMeter.meter_number,
        ...alertForm
      });
      toast.success("Alert created successfully");
      setShowAddAlert(false);
      fetchDashboard();
    } catch (error) {
      toast.error("Failed to create alert");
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
      {/* Header */}
      <div className="flex justify-between items-center">
        <div>
          <h1 className="text-2xl font-bold">Real-Time Monitoring</h1>
          <p className="text-muted-foreground">Track your electricity and water usage in real-time</p>
        </div>
      </div>

      {/* Summary Cards */}
      <div className="grid grid-cols-1 md:grid-cols-4 gap-4">
        <div className="bg-card border border-border/50 rounded-xl p-4">
          <div className="flex items-center gap-3">
            <div className="p-2 rounded-lg bg-emerald-500/10">
              <Gauge className="w-5 h-5 text-emerald-500" />
            </div>
            <div>
              <p className="text-sm text-muted-foreground">Total Meters</p>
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
              <p className="text-sm text-muted-foreground">Total Balance</p>
              <p className="text-xl font-bold">MWK {(dashboard?.summary?.total_balance || 0).toLocaleString()}</p>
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

      {/* Main Content */}
      <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
        {/* Meter List */}
        <div className="bg-card border border-border/50 rounded-xl p-4">
          <h2 className="font-semibold mb-4">Your Meters</h2>
          <div className="space-y-3">
            {dashboard?.meters?.length === 0 ? (
              <p className="text-muted-foreground text-sm">No meters being monitored. Add meters from your transaction history.</p>
            ) : (
              dashboard?.meters?.map((meter) => (
                <div key={`${meter.meter_number}_${meter.provider_code}`}
                  onClick={() => { setSelectedMeter(meter); fetchMeterHistory(meter); }}
                  className={`p-3 rounded-lg border cursor-pointer transition-all ${selectedMeter?.meter_number === meter.meter_number ? "border-emerald-500 bg-emerald-500/10" : "border-border/50 hover:bg-muted/50"}`}
                  data-testid={`monitor-meter-${meter.meter_number}`}>
                  <div className="flex items-center gap-3">
                    <div className={`p-2 rounded-lg ${meter.provider_code.toLowerCase().includes("escom") ? "bg-yellow-500/10" : "bg-blue-500/10"}`}>
                      {meter.provider_code.toLowerCase().includes("escom") ? <Zap className="w-4 h-4 text-yellow-500" /> : <Droplets className="w-4 h-4 text-blue-500" />}
                    </div>
                    <div className="flex-1">
                      <p className="font-medium text-sm">{meter.meter_number}</p>
                      <p className="text-xs text-muted-foreground">{meter.provider_code}</p>
                    </div>
                    {(meter.balance_units || 0) < 50 && (
                      <AlertTriangle className="w-4 h-4 text-orange-500" />
                    )}
                  </div>
                  <div className="mt-2 grid grid-cols-2 gap-2 text-xs">
                    <div>
                      <p className="text-muted-foreground">Balance</p>
                      <p className="font-medium">{meter.balance_units?.toFixed(1) || "N/A"} units</p>
                    </div>
                    <div>
                      <p className="text-muted-foreground">Est. Days</p>
                      <p className="font-medium">{meter.estimated_days_remaining || "N/A"}</p>
                    </div>
                  </div>
                </div>
              ))
            )}
          </div>
        </div>

        {/* Meter Details */}
        <div className="lg:col-span-2 space-y-4">
          {selectedMeter ? (
            <>
              {/* Usage Stats */}
              <div className="bg-card border border-border/50 rounded-xl p-4">
                <div className="flex justify-between items-center mb-4">
                  <h2 className="font-semibold">Usage Statistics</h2>
                  <div className="flex gap-2">
                    {["week", "month", "year"].map((period) => (
                      <button key={period} onClick={() => { setHistoryPeriod(period); fetchMeterHistory(selectedMeter); }}
                        className={`px-3 py-1 text-sm rounded-lg transition-all ${historyPeriod === period ? "bg-emerald-500 text-white" : "bg-muted hover:bg-muted/80"}`}>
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

              {/* Alerts Section */}
              <div className="bg-card border border-border/50 rounded-xl p-4">
                <div className="flex justify-between items-center mb-4">
                  <h2 className="font-semibold">Alerts</h2>
                  <button onClick={() => setShowAddAlert(true)} className="flex items-center gap-1 text-sm text-emerald-500 hover:text-emerald-400">
                    <Plus className="w-4 h-4" /> Add Alert
                  </button>
                </div>
                {dashboard?.alerts?.filter(a => a.meter_number === selectedMeter.meter_number).length === 0 ? (
                  <p className="text-muted-foreground text-sm">No alerts configured for this meter</p>
                ) : (
                  <div className="space-y-2">
                    {dashboard?.alerts?.filter(a => a.meter_number === selectedMeter.meter_number).map((alert) => (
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
              <p className="text-muted-foreground">Select a meter to view details</p>
            </div>
          )}
        </div>
      </div>

      {/* Add Alert Modal */}
      <AnimatePresence>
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
