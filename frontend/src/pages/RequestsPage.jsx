/**
 * Requests Page — service requests, faults, and support
 */
import React, { useState, useEffect } from 'react';
import { useNavigate } from 'react-router-dom';
import { motion } from 'framer-motion';
import { toast } from 'sonner';
import axios from 'axios';
import {
  Zap, Droplets, Gauge, Receipt, AlertCircle, ChevronRight, Loader2, Sparkles
} from 'lucide-react';
import { API_URL } from '../config';

const api = axios.create({ baseURL: API_URL });
api.interceptors.request.use((config) => {
  const token = localStorage.getItem('auth_token');
  if (token) config.headers.Authorization = `Bearer ${token}`;
  return config;
});

const QUICK_REQUESTS = [
  { type: 'outage', label: 'Power Outage', icon: Zap, color: 'text-yellow-500', bg: 'bg-yellow-500/10' },
  { type: 'leak', label: 'Water Leak', icon: Droplets, color: 'text-cyan-500', bg: 'bg-cyan-500/10' },
  { type: 'meter_fault', label: 'Meter Fault', icon: Gauge, color: 'text-orange-500', bg: 'bg-orange-500/10' },
  { type: 'billing_issue', label: 'Billing Issue', icon: Receipt, color: 'text-primary', bg: 'bg-primary/10' },
];

export default function RequestsPage() {
  const navigate = useNavigate();
  const [reports, setReports] = useState([]);
  const [loading, setLoading] = useState(true);
  const [showForm, setShowForm] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [form, setForm] = useState({
    report_type: 'outage',
    provider_code: 'ESCOM',
    title: '',
    description: '',
    area: '',
  });

  useEffect(() => { fetchReports(); }, []);

  const fetchReports = async () => {
    try {
      const res = await api.get('/community/reports/mine');
      setReports(res.data);
    } catch {
      toast.error('Failed to load requests');
    } finally {
      setLoading(false);
    }
  };

  const openForm = (type, label) => {
    setForm((f) => ({ ...f, report_type: type, title: label }));
    setShowForm(true);
  };

  const submitReport = async () => {
    if (!form.title.trim()) {
      toast.error('Please enter a title');
      return;
    }
    setSubmitting(true);
    try {
      await api.post('/community/reports', form);
      toast.success('Request submitted');
      setShowForm(false);
      setForm({ report_type: 'outage', provider_code: 'ESCOM', title: '', description: '', area: '' });
      fetchReports();
    } catch (e) {
      toast.error(e.response?.data?.detail || 'Failed to submit');
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <motion.div initial={{ opacity: 0, y: 16 }} animate={{ opacity: 1, y: 0 }} className="space-y-6">
      <div>
        <h1 className="page-title">Requests</h1>
        <p className="page-subtitle">Report faults, track issues, and get support</p>
      </div>

      <section>
        <h2 className="refero-section-title">Report an issue</h2>
        <div className="flex gap-3 overflow-x-auto pb-2">
          {QUICK_REQUESTS.map((item) => (
            <button
              key={item.type}
              type="button"
              onClick={() => openForm(item.type, item.label)}
              className="report-issue-tile"
              style={{ borderColor: `${item.color.includes('yellow') ? '#facc15' : item.color.includes('cyan') ? '#06b6d4' : item.color.includes('orange') ? '#f59e0b' : '#7c3aed'}40` }}
              data-testid={`request-${item.type}`}
            >
              <div className={`w-10 h-10 rounded-xl ${item.bg} flex items-center justify-center`}>
                <item.icon className={`w-5 h-5 ${item.color}`} />
              </div>
              <div className="mt-auto">
                <p className="font-bold text-sm">{item.label}</p>
                <p className={`text-xs mt-0.5 ${item.color}`}>Report →</p>
              </div>
            </button>
          ))}
        </div>
      </section>

      <button
        type="button"
        onClick={() => navigate('/features?tab=emergency')}
        className="w-full flex items-center gap-4 p-4 rounded-2xl border border-orange-500/30 bg-orange-500/5 hover:bg-orange-500/10 transition-all text-left"
      >
        <div className="w-11 h-11 rounded-xl bg-orange-500/15 flex items-center justify-center">
          <AlertCircle className="w-5 h-5 text-orange-500" />
        </div>
        <div className="flex-1">
          <p className="font-semibold">Emergency Credit</p>
          <p className="text-xs text-muted-foreground">21-day line of credit when you need power urgently</p>
        </div>
        <ChevronRight className="w-5 h-5 text-muted-foreground" />
      </button>

      <section>
        <div className="flex items-center justify-between mb-3">
          <h2 className="refero-section-title !mb-0">My requests</h2>
          <button
            type="button"
            onClick={() => navigate('/smart')}
            className="text-sm text-primary flex items-center gap-1 hover:underline"
          >
            <Sparkles className="w-4 h-4" /> Automation
          </button>
        </div>

        {loading ? (
          <div className="flex justify-center py-12">
            <Loader2 className="w-8 h-8 animate-spin text-primary" />
          </div>
        ) : reports.length === 0 ? (
          <div className="text-center py-12 bg-card border border-border/50 rounded-2xl">
            <p className="text-muted-foreground">No service requests yet</p>
            <p className="text-sm text-muted-foreground mt-1">Report outages, leaks, or meter faults in your area</p>
          </div>
        ) : (
          <div className="inset-list-card">
            {reports.map((report) => (
              <div key={report.id} className="flex items-center gap-4 p-4">
                <div className="w-10 h-10 rounded-xl bg-primary/10 flex items-center justify-center shrink-0">
                  <Zap className="w-5 h-5 text-primary" />
                </div>
                <div className="flex-1 min-w-0">
                  <p className="font-medium truncate">{report.title}</p>
                  <p className="text-xs text-muted-foreground">{report.area || report.provider_code}</p>
                </div>
                <span className={`text-xs font-semibold px-2 py-1 rounded-full ${
                  report.status === 'resolved' ? 'status-success' : 'status-pending'
                }`}>
                  {report.status}
                </span>
              </div>
            ))}
          </div>
        )}
      </section>

      {showForm && (
        <div className="modal-backdrop flex items-end sm:items-center justify-center p-4" onClick={() => setShowForm(false)}>
          <motion.div
            initial={{ opacity: 0, y: 24 }}
            animate={{ opacity: 1, y: 0 }}
            className="bg-card border border-border rounded-2xl p-6 w-full max-w-md"
            onClick={(e) => e.stopPropagation()}
          >
            <h3 className="text-lg font-bold mb-4">Submit request</h3>
            <div className="space-y-3">
              <input
                className="input-field w-full rounded-lg px-3 py-2 border"
                placeholder="Title"
                value={form.title}
                onChange={(e) => setForm({ ...form, title: e.target.value })}
              />
              <input
                className="input-field w-full rounded-lg px-3 py-2 border"
                placeholder="Area / Location"
                value={form.area}
                onChange={(e) => setForm({ ...form, area: e.target.value })}
              />
              <select
                className="input-field w-full rounded-lg px-3 py-2 border"
                value={form.provider_code}
                onChange={(e) => setForm({ ...form, provider_code: e.target.value })}
              >
                <option value="ESCOM">ESCOM</option>
                <option value="LLWB">Lilongwe Water</option>
                <option value="BWB">Blantyre Water</option>
              </select>
              <textarea
                className="input-field w-full rounded-lg px-3 py-2 border"
                placeholder="Details (optional)"
                rows={3}
                value={form.description}
                onChange={(e) => setForm({ ...form, description: e.target.value })}
              />
            </div>
            <div className="flex gap-3 mt-5">
              <button type="button" onClick={() => setShowForm(false)} className="btn-secondary flex-1 py-2.5 rounded-xl">
                Cancel
              </button>
              <button
                type="button"
                onClick={submitReport}
                disabled={submitting}
                className="btn-primary flex-1 py-2.5 rounded-xl disabled:opacity-50"
              >
                {submitting ? 'Submitting…' : 'Submit'}
              </button>
            </div>
          </motion.div>
        </div>
      )}
    </motion.div>
  );
}
