/**
 * Dashboard (Home) — EcoCare-inspired card layout with purple gradient
 */
import React, { useState, useEffect } from 'react';
import { useNavigate } from 'react-router-dom';
import { motion } from 'framer-motion';
import {
  Zap, Droplets, Tv, Receipt, ChevronRight, Bell, LayoutGrid, AlertCircle,
  CreditCard, Users, TrendingUp, Wallet, Gauge, BatteryWarning, Activity
} from 'lucide-react';
import axios from 'axios';
import { useAuth } from '../contexts/AuthContext';
import { useLanguage } from '../contexts/LanguageContext';
import TransactionItem from '../components/TransactionItem';
import { API_URL } from '../config';
import { effectiveBalanceFromMeter, unitLabel } from '../utils/balanceEstimate';

const api = axios.create({ baseURL: API_URL });
api.interceptors.request.use((config) => {
  const token = localStorage.getItem('auth_token');
  if (token) config.headers.Authorization = `Bearer ${token}`;
  return config;
});

function isUtilityMeter(code) {
  const c = (code || '').toUpperCase();
  return c.includes('ESCOM') || c.includes('LWB') || c.includes('BWB') || c.includes('NRWB') || c.includes('WATER');
}

const Dashboard = () => {
  const { user } = useAuth();
  const { t } = useLanguage();
  const navigate = useNavigate();
  const [stats, setStats] = useState(null);
  const [meterDashboard, setMeterDashboard] = useState(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => { fetchStats(); }, []);

  const fetchStats = async () => {
    try {
      const token = localStorage.getItem('auth_token');
      const headers = { Authorization: `Bearer ${token}` };
      const [statsRes, monitoringRes] = await Promise.all([
        axios.get(`${API_URL}/dashboard/stats`, { headers }),
        api.get('/monitoring/dashboard', { params: { sync_live: false } }).catch(() => ({ data: null })),
      ]);
      setStats(statsRes.data);
      setMeterDashboard(monitoringRes.data);
    } catch (error) {
      console.error('Failed to fetch stats:', error);
    } finally {
      setLoading(false);
    }
  };

  const greeting = () => {
    const h = new Date().getHours();
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  };

  if (loading) {
    return (
      <div className="space-y-6 max-w-5xl">
        <div className="h-12 loading-shimmer rounded-xl w-2/3" />
        <div className="grid sm:grid-cols-2 lg:grid-cols-4 gap-4">
          {[1, 2, 3, 4].map((i) => <div key={i} className="h-24 loading-shimmer rounded-xl" />)}
        </div>
        <div className="h-52 loading-shimmer rounded-2xl" />
      </div>
    );
  }

  const firstName = user?.full_name?.split(' ')[0] || 'User';
  const monthSpend = stats?.total_spent || 0;
  const utilityMeters = (meterDashboard?.meters || [])
    .filter((m) => isUtilityMeter(m.provider_code))
    .slice(0, 3);

  const statCards = [
    { icon: Wallet, label: 'Spent this month', value: `MWK ${monthSpend.toLocaleString()}`, trend: 'Utility payments' },
    { icon: CreditCard, label: 'Payments made', value: String(stats?.total_tokens || 0), trend: 'Completed' },
    { icon: Users, label: 'Saved meters', value: String(stats?.saved_accounts || 0), trend: 'Quick access' },
    { icon: TrendingUp, label: 'Active services', value: '4', trend: 'ESCOM · Water · TV · Tax' },
  ];

  const quickPay = [
    { icon: Zap, label: t('electricity'), path: '/buy?provider=ESCOM', color: 'text-yellow-500', bg: 'bg-yellow-500/10' },
    { icon: Droplets, label: t('water'), path: '/buy?provider=LWB', color: 'text-cyan-500', bg: 'bg-cyan-500/10' },
    { icon: Tv, label: 'TV', path: '/buy?provider=DSTV', color: 'text-violet-500', bg: 'bg-violet-500/10' },
    { icon: Receipt, label: 'MRA Tax', path: '/buy?provider=MRA', color: 'text-purple-500', bg: 'bg-purple-500/10' },
  ];

  const utilities = [
    { label: 'Electricity', sub: 'ESCOM · Prepaid & postpaid', icon: Zap, iconBg: 'bg-yellow-500/10', iconColor: 'text-yellow-500', path: '/buy?provider=ESCOM' },
    { label: 'Water', sub: 'Pay bills & buy tokens', icon: Droplets, iconBg: 'bg-cyan-500/10', iconColor: 'text-cyan-500', path: '/buy?provider=LWB' },
    { label: 'TV & Internet', sub: 'DStv · GOtv · StarTimes', icon: Tv, iconBg: 'bg-violet-500/10', iconColor: 'text-violet-500', path: '/buy?provider=DSTV' },
    { label: 'MRA Tax', sub: 'Pay tax via TPIN', icon: Receipt, iconBg: 'bg-purple-500/10', iconColor: 'text-purple-500', path: '/buy?provider=MRA' },
  ];

  return (
    <motion.div initial={{ opacity: 0, y: 16 }} animate={{ opacity: 1, y: 0 }} className="space-y-6 max-w-5xl">
      <div className="eco-page-header">
        <div className="badges">
          <span className="eco-badge eco-badge-muted">Your dashboard</span>
          <span className="eco-badge eco-badge-brand">All services active</span>
        </div>
        <h1 className="eco-page-title">{greeting()}, {firstName}</h1>
        <p className="eco-page-desc">Track spending, pay bills, and manage all your utility accounts in one place.</p>
      </div>

      <div className="grid lg:grid-cols-3 gap-6">
        <div className="lg:col-span-2 space-y-6">
          <div className="eco-hero-panel" data-testid="balance-card">
            <div className="relative z-10">
              <p className="text-xs font-semibold uppercase tracking-wider text-white/70">Monthly spending</p>
              <p className="text-3xl sm:text-4xl font-extrabold mt-1 balance-display">MWK {monthSpend.toLocaleString()}</p>
              <p className="text-sm text-white/75 mt-2">All utility payments tracked in real time</p>
              <div className="flex gap-3 mt-5">
                <button type="button" onClick={() => navigate('/buy')} className="inline-flex items-center gap-2 px-5 py-2.5 rounded-xl font-semibold text-sm text-white bg-white/20 border-2 border-white/80 hover:bg-white/30 transition-all">
                  <Zap className="w-4 h-4 text-white" /> Pay now
                </button>
                <button type="button" onClick={() => navigate('/bills')} className="eco-btn-outline !border-white/30 !text-white !bg-white/10 hover:!bg-white/20">
                  View bills
                </button>
              </div>
            </div>
          </div>

          <section data-testid="home-meter-balances">
            <div className="flex items-center justify-between mb-3">
              <h2 className="text-base font-bold">Units remaining</h2>
              <button type="button" onClick={() => navigate('/monitoring')} className="text-sm text-primary font-medium flex items-center gap-0.5">
                Monitor <Activity className="w-4 h-4" />
              </button>
            </div>
            {utilityMeters.length === 0 ? (
              <div className="eco-card eco-card-padded text-center">
                <Gauge className="w-8 h-8 mx-auto mb-2 text-[var(--eco-muted)] opacity-50" />
                <p className="text-sm font-medium">No meters tracked yet</p>
                <p className="text-xs text-[var(--eco-muted)] mt-1">Buy a token or open Monitoring to start live unit tracking.</p>
                <button type="button" onClick={() => navigate('/monitoring')} className="eco-btn-primary mt-4 !text-sm">
                  Open Monitoring
                </button>
              </div>
            ) : (
              <div className="space-y-3">
                {utilityMeters.map((meter) => {
                  const isElectricity = meter.provider_code?.toLowerCase().includes('escom');
                  const balance = effectiveBalanceFromMeter(meter);
                  const estimate = meter.balance_estimate || {};
                  const needsRecharge = estimate.needs_recharge;
                  const Icon = isElectricity ? Zap : Droplets;
                  const iconBg = isElectricity ? 'bg-yellow-500/10' : 'bg-cyan-500/10';
                  const iconColor = isElectricity ? 'text-yellow-500' : 'text-cyan-500';

                  return (
                    <button
                      key={`${meter.meter_number}_${meter.provider_code}`}
                      type="button"
                      onClick={() => navigate('/monitoring')}
                      className={`eco-card eco-card-padded w-full flex items-center gap-3 text-left hover:border-primary/30 transition-colors ${needsRecharge ? 'border-orange-500/40' : ''}`}
                    >
                      <div className={`w-11 h-11 rounded-xl flex items-center justify-center shrink-0 ${iconBg}`}>
                        <Icon className={`w-5 h-5 ${iconColor}`} />
                      </div>
                      <div className="flex-1 min-w-0">
                        <p className="font-semibold text-sm">{meter.provider_code}</p>
                        <p className="text-xs text-[var(--eco-muted)] truncate">{meter.meter_number}</p>
                        {meter.balance_source === 'paychangu_live' && (
                          <p className="text-xs text-emerald-500">Live via PayChangu</p>
                        )}
                        {meter.balance_source === 'estimated' && (
                          <p className="text-xs text-blue-500">Estimated from usage</p>
                        )}
                      </div>
                      <div className="text-right shrink-0">
                        <p className={`text-lg font-extrabold ${needsRecharge ? 'text-orange-500' : 'text-primary'}`}>
                          {balance.toFixed(1)} {unitLabel(meter.provider_code)}
                        </p>
                        {estimate.estimated_days_remaining != null && (
                          <p className="text-xs text-[var(--eco-muted)]">~{estimate.estimated_days_remaining} days left</p>
                        )}
                        {needsRecharge && (
                          <p className="text-xs text-orange-500 font-semibold flex items-center justify-end gap-1">
                            <BatteryWarning className="w-3 h-3" /> Top up soon
                          </p>
                        )}
                      </div>
                      <ChevronRight className="w-4 h-4 text-[var(--eco-muted)] shrink-0" />
                    </button>
                  );
                })}
              </div>
            )}
          </section>

          <section>
            <div className="flex items-center justify-between mb-3">
              <h2 className="text-base font-bold">Quick pay</h2>
              <button type="button" onClick={() => navigate('/services')} className="text-sm text-primary font-medium flex items-center gap-0.5">
                All services <ChevronRight className="w-4 h-4" />
              </button>
            </div>
            <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
              {quickPay.map((item) => (
                <button
                  key={item.label}
                  type="button"
                  onClick={() => navigate(item.path)}
                  className="eco-card eco-card-padded flex flex-col items-center gap-2 hover:border-primary/30 transition-colors"
                  data-testid={item.label === 'Electricity' ? 'quick-pay-electricity' : undefined}
                >
                  <div className={`w-11 h-11 rounded-xl flex items-center justify-center ${item.bg}`}>
                    <item.icon className={`w-5 h-5 ${item.color}`} />
                  </div>
                  <span className="text-xs font-semibold">{item.label}</span>
                </button>
              ))}
            </div>
          </section>

          <section>
            <div className="flex items-center justify-between mb-3">
              <h2 className="text-base font-bold">My utilities</h2>
              <button type="button" onClick={() => navigate('/services')} className="text-sm text-primary font-medium">Manage</button>
            </div>
            <div className="eco-list-card">
              {utilities.map((svc) => (
                <button key={svc.label} type="button" className="eco-list-item w-full" onClick={() => navigate(svc.path)}>
                  <div className={`eco-list-icon ${svc.iconBg}`}>
                    <svc.icon className={`w-5 h-5 ${svc.iconColor}`} />
                  </div>
                  <div className="flex-1 min-w-0 text-left">
                    <p className="font-semibold text-sm">{svc.label}</p>
                    <p className="text-xs text-[var(--eco-muted)] truncate">{svc.sub}</p>
                  </div>
                  <span className="eco-pill eco-pill-success">Active</span>
                  <ChevronRight className="w-4 h-4 text-[var(--eco-muted)]" />
                </button>
              ))}
            </div>
          </section>
        </div>

        <div className="space-y-4">
          {statCards.map((card) => (
            <div key={card.label} className="eco-stat-card">
              <div className="eco-stat-icon">
                <card.icon className="w-5 h-5" />
              </div>
              <div>
                <p className="eco-stat-value">{card.value}</p>
                <p className="eco-stat-label">{card.label}</p>
                <p className="eco-stat-trend">{card.trend}</p>
              </div>
            </div>
          ))}

          <div className="eco-card eco-card-padded">
            <div className="flex items-center gap-2 mb-3">
              <Bell className="w-4 h-4 text-primary" />
              <h3 className="text-sm font-bold">Upcoming bills</h3>
            </div>
            {stats?.expiring_subscriptions?.length > 0 ? (
              <div className="space-y-2">
                {stats.expiring_subscriptions.slice(0, 3).map((sub, i) => (
                  <div key={i} className="flex justify-between text-sm py-1.5 border-b border-[var(--eco-border)] last:border-0">
                    <span className="font-medium">{sub.provider_code}</span>
                    <span className="text-[var(--eco-muted)] text-xs">{sub.days_left === 0 ? 'Today' : `${sub.days_left}d left`}</span>
                  </div>
                ))}
              </div>
            ) : (
              <p className="text-sm text-[var(--eco-muted)]">No renewals due soon</p>
            )}
            <button type="button" onClick={() => navigate('/features')} className="mt-3 text-xs text-primary font-semibold flex items-center gap-1">
              <AlertCircle className="w-3.5 h-3.5" /> Emergency credit
            </button>
          </div>
        </div>
      </div>

      <section>
        <div className="flex items-center justify-between mb-3">
          <h2 className="text-base font-bold">Recent activity</h2>
          <button type="button" onClick={() => navigate('/bills')} className="text-sm text-primary font-medium flex items-center gap-0.5">
            See all <ChevronRight className="w-4 h-4" />
          </button>
        </div>
        <div className="eco-list-card" data-testid="recent-transactions">
          {stats?.recent_transactions?.length > 0 ? (
            stats.recent_transactions.map((tx) => (
              <TransactionItem key={tx.id} transaction={tx} compact eco />
            ))
          ) : (
            <div className="text-center py-12 px-4">
              <LayoutGrid className="w-10 h-10 mx-auto mb-2 text-[var(--eco-muted)] opacity-40" />
              <p className="text-[var(--eco-muted)]">No payments yet</p>
              <button type="button" onClick={() => navigate('/buy')} className="eco-btn-primary mt-4 !text-sm">
                Pay a bill
              </button>
            </div>
          )}
        </div>
      </section>
    </motion.div>
  );
};

export default Dashboard;
