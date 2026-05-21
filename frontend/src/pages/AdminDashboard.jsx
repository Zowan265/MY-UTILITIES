/**
 * Admin Dashboard Page Component
 */
import React, { useState, useEffect } from 'react';
import { motion } from 'framer-motion';
import { Shield, Users, TrendingUp, Activity, BarChart3, RefreshCw, Zap, Tv, Droplets } from 'lucide-react';
import axios from 'axios';
import { toast } from 'sonner';
import { API_URL, BACKEND_URL } from '../config';
import { getAdminApiHeaders } from '../lib/adminApi';


const AdminDashboard = () => {
  const [analytics, setAnalytics] = useState(null);
  const [loading, setLoading] = useState(true);
  const [activeTab, setActiveTab] = useState("overview");

  useEffect(() => { fetchAnalytics(); }, []);

  const fetchAnalytics = async () => {
    try {
      const token = localStorage.getItem("auth_token");
      const response = await axios.get(`${API_URL}/admin/analytics`, {
        headers: getAdminApiHeaders(token),
      });
      setAnalytics(response.data);
    } catch (error) {
      toast.error("Failed to load analytics");
    } finally {
      setLoading(false);
    }
  };

  if (loading) {
    return (
      <div className="space-y-6">
        <div className="h-8 w-48 loading-shimmer rounded" />
        <div className="grid grid-cols-1 md:grid-cols-4 gap-4">
          {[1, 2, 3, 4].map(i => <div key={i} className="h-32 loading-shimmer rounded-xl" />)}
        </div>
      </div>
    );
  }

  return (
    <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-bold flex items-center gap-2">
            <Shield className="w-6 h-6 text-primary" /> Admin Dashboard
          </h1>
          <p className="text-muted-foreground">Monitor users and services</p>
        </div>
        <button onClick={fetchAnalytics} className="flex items-center gap-2 px-4 py-2 bg-muted rounded-lg hover:bg-muted/80">
          <RefreshCw className="w-4 h-4" /> Refresh
        </button>
      </div>

      {/* Stats Cards */}
      <div className="grid grid-cols-1 md:grid-cols-4 gap-4">
        <div className="bg-card border border-border/50 rounded-xl p-6">
          <div className="flex items-center gap-4">
            <div className="w-12 h-12 bg-blue-500/20 rounded-xl flex items-center justify-center">
              <Users className="w-6 h-6 text-blue-500" />
            </div>
            <div>
              <p className="text-muted-foreground text-sm">Total Users</p>
              <p className="text-2xl font-bold">{analytics?.users?.total || 0}</p>
            </div>
          </div>
          <p className="text-xs text-muted-foreground mt-2">+{analytics?.users?.new_last_30_days || 0} in last 30 days</p>
        </div>

        <div className="bg-card border border-border/50 rounded-xl p-6">
          <div className="flex items-center gap-4">
            <div className="w-12 h-12 bg-emerald-500/20 rounded-xl flex items-center justify-center">
              <TrendingUp className="w-6 h-6 text-emerald-500" />
            </div>
            <div>
              <p className="text-muted-foreground text-sm">Total Revenue</p>
              <p className="text-2xl font-bold">MWK {(analytics?.revenue?.total || 0).toLocaleString()}</p>
            </div>
          </div>
        </div>

        <div className="bg-card border border-border/50 rounded-xl p-6">
          <div className="flex items-center gap-4">
            <div className="w-12 h-12 bg-purple-500/20 rounded-xl flex items-center justify-center">
              <Activity className="w-6 h-6 text-purple-500" />
            </div>
            <div>
              <p className="text-muted-foreground text-sm">Transactions</p>
              <p className="text-2xl font-bold">{analytics?.transactions?.total || 0}</p>
            </div>
          </div>
          <p className="text-xs text-emerald-500 mt-2">{analytics?.transactions?.successful || 0} successful</p>
        </div>

        <div className="bg-card border border-border/50 rounded-xl p-6">
          <div className="flex items-center gap-4">
            <div className="w-12 h-12 bg-yellow-500/20 rounded-xl flex items-center justify-center">
              <BarChart3 className="w-6 h-6 text-yellow-500" />
            </div>
            <div>
              <p className="text-muted-foreground text-sm">Success Rate</p>
              <p className="text-2xl font-bold">
                {analytics?.transactions?.total > 0 
                  ? Math.round((analytics.transactions.successful / analytics.transactions.total) * 100) 
                  : 0}%
              </p>
            </div>
          </div>
        </div>
      </div>

      {/* Tabs */}
      <div className="flex gap-2 border-b border-border/50">
        {["overview", "users", "transactions"].map(tab => (
          <button key={tab} onClick={() => setActiveTab(tab)}
            className={`px-4 py-2 font-medium transition-all ${activeTab === tab ? "text-primary border-b-2 border-primary" : "text-muted-foreground hover:text-foreground"}`}>
            {tab.charAt(0).toUpperCase() + tab.slice(1)}
          </button>
        ))}
      </div>

      {/* Tab Content */}
      {activeTab === "overview" && (
        <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
          {/* Service Breakdown */}
          <div className="bg-card border border-border/50 rounded-xl p-6">
            <h3 className="font-semibold mb-4">Service Breakdown</h3>
            {analytics?.service_breakdown?.length > 0 ? (
              <div className="space-y-3">
                {analytics.service_breakdown.map((service, idx) => (
                  <div key={idx} className="flex items-center justify-between">
                    <div className="flex items-center gap-3">
                      <div className={`w-8 h-8 rounded-lg flex items-center justify-center ${
                        service._id === "ESCOM" ? "bg-yellow-500/20" :
                        ["DSTV", "GOTV"].includes(service._id) ? "bg-blue-500/20" : "bg-cyan-500/20"
                      }`}>
                        {service._id === "ESCOM" ? <Zap className="w-4 h-4 text-yellow-500" /> :
                         ["DSTV", "GOTV"].includes(service._id) ? <Tv className="w-4 h-4 text-blue-500" /> :
                         <Droplets className="w-4 h-4 text-cyan-500" />}
                      </div>
                      <div>
                        <p className="font-medium">{service._id}</p>
                        <p className="text-xs text-muted-foreground">{service.count} transactions</p>
                      </div>
                    </div>
                    <p className="font-semibold">MWK {service.revenue.toLocaleString()}</p>
                  </div>
                ))}
              </div>
            ) : (
              <p className="text-muted-foreground text-center py-8">No data yet</p>
            )}
          </div>

          {/* Daily Stats */}
          <div className="bg-card border border-border/50 rounded-xl p-6">
            <h3 className="font-semibold mb-4">Last 7 Days</h3>
            {analytics?.daily_stats?.length > 0 ? (
              <div className="space-y-2">
                {analytics.daily_stats.map((day, idx) => (
                  <div key={idx} className="flex items-center justify-between py-2 border-b border-border/30 last:border-0">
                    <span className="text-muted-foreground">{day.day} ({day.date})</span>
                    <div className="text-right">
                      <p className="font-medium">{day.transactions} txns</p>
                      <p className="text-xs text-muted-foreground">MWK {day.revenue.toLocaleString()}</p>
                    </div>
                  </div>
                ))}
              </div>
            ) : (
              <p className="text-muted-foreground text-center py-8">No data yet</p>
            )}
          </div>
        </div>
      )}

      {activeTab === "users" && (
        <div className="bg-card border border-border/50 rounded-xl p-6">
          <h3 className="font-semibold mb-4">Recent Users</h3>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border/50">
                  <th className="text-left py-3 px-4 text-muted-foreground font-medium">Name</th>
                  <th className="text-left py-3 px-4 text-muted-foreground font-medium">Phone</th>
                  <th className="text-left py-3 px-4 text-muted-foreground font-medium">Joined</th>
                  <th className="text-left py-3 px-4 text-muted-foreground font-medium">Role</th>
                </tr>
              </thead>
              <tbody>
                {analytics?.recent_users?.map((user, idx) => (
                  <tr key={idx} className="border-b border-border/30 hover:bg-muted/30">
                    <td className="py-3 px-4">{user.full_name || "—"}</td>
                    <td className="py-3 px-4 font-mono text-sm">{user.phone}</td>
                    <td className="py-3 px-4 text-muted-foreground">{new Date(user.created_at).toLocaleDateString()}</td>
                    <td className="py-3 px-4">
                      {user.is_admin ? (
                        <span className="px-2 py-1 bg-primary/20 text-primary text-xs rounded">Admin</span>
                      ) : (
                        <span className="px-2 py-1 bg-muted text-muted-foreground text-xs rounded">User</span>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      )}

      {activeTab === "transactions" && (
        <div className="bg-card border border-border/50 rounded-xl p-6">
          <h3 className="font-semibold mb-4">Recent Transactions</h3>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border/50">
                  <th className="text-left py-3 px-4 text-muted-foreground font-medium">Reference</th>
                  <th className="text-left py-3 px-4 text-muted-foreground font-medium">Service</th>
                  <th className="text-left py-3 px-4 text-muted-foreground font-medium">Amount</th>
                  <th className="text-left py-3 px-4 text-muted-foreground font-medium">Status</th>
                  <th className="text-left py-3 px-4 text-muted-foreground font-medium">Date</th>
                </tr>
              </thead>
              <tbody>
                {analytics?.recent_transactions?.map((tx, idx) => (
                  <tr key={idx} className="border-b border-border/30 hover:bg-muted/30">
                    <td className="py-3 px-4 font-mono text-sm">{tx.reference}</td>
                    <td className="py-3 px-4">{tx.provider_code}</td>
                    <td className="py-3 px-4 font-semibold">MWK {tx.amount.toLocaleString()}</td>
                    <td className="py-3 px-4">
                      <span className={`px-2 py-1 text-xs rounded ${
                        tx.status === "success" ? "bg-emerald-500/20 text-emerald-500" :
                        tx.status === "failed" ? "bg-red-500/20 text-red-500" :
                        "bg-yellow-500/20 text-yellow-500"
                      }`}>{tx.status}</span>
                    </td>
                    <td className="py-3 px-4 text-muted-foreground">{new Date(tx.created_at).toLocaleString()}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      )}
    </motion.div>
  );
};

export default AdminDashboard;