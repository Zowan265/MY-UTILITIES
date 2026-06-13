/**
 * Bills / Transactions Page — EcoCare-inspired list & filters
 */
import React, { useState, useEffect, Fragment } from 'react';
import { useNavigate } from 'react-router-dom';
import { motion } from 'framer-motion';
import { Receipt, Search, CreditCard, CheckCircle2, Clock, XCircle } from 'lucide-react';
import axios from 'axios';
import { toast } from 'sonner';
import TransactionItem from '../components/TransactionItem';
import { API_URL } from '../config';

const SEGMENTS = [
  { label: 'All', value: 'all', icon: Receipt },
  { label: 'Paid', value: 'completed', icon: CheckCircle2 },
  { label: 'Pending', value: 'pending', icon: Clock },
  { label: 'Failed', value: 'failed', icon: XCircle },
];

const HistoryPage = () => {
  const navigate = useNavigate();
  const [transactions, setTransactions] = useState([]);
  const [loading, setLoading] = useState(true);
  const [search, setSearch] = useState('');
  const [statusFilter, setStatusFilter] = useState('all');

  useEffect(() => { fetchTransactions(); }, []);

  const fetchTransactions = async () => {
    try {
      const token = localStorage.getItem('auth_token');
      const response = await axios.get(`${API_URL}/transactions`, {
        headers: { Authorization: `Bearer ${token}` },
      });
      setTransactions(response.data);
    } catch {
      toast.error('Failed to load bills');
    } finally {
      setLoading(false);
    }
  };

  const filtered = transactions.filter((tx) => {
    if (statusFilter !== 'all' && tx.status !== statusFilter) return false;
    if (!search.trim()) return true;
    const q = search.toLowerCase();
    return (
      tx.account_number?.toLowerCase().includes(q) ||
      tx.provider_code?.toLowerCase().includes(q) ||
      tx.reference?.toLowerCase().includes(q)
    );
  });

  const totalSpent = filtered
    .filter((t) => t.status === 'completed')
    .reduce((sum, t) => sum + (t.amount || 0), 0);

  const pendingCount = filtered.filter((t) => t.status === 'pending').length;
  const completedCount = filtered.filter((t) => t.status === 'completed').length;

  if (loading) {
    return (
      <div className="space-y-4 max-w-4xl">
        <div className="h-10 loading-shimmer rounded w-48" />
        <div className="grid sm:grid-cols-3 gap-4">
          {[1, 2, 3].map((i) => <div key={i} className="h-24 loading-shimmer rounded-xl" />)}
        </div>
        {[1, 2, 3].map((i) => <div key={i} className="h-16 loading-shimmer rounded-xl" />)}
      </div>
    );
  }

  return (
    <motion.div initial={{ opacity: 0, y: 16 }} animate={{ opacity: 1, y: 0 }} className="space-y-6 max-w-4xl">
      <div className="eco-page-header">
        <div className="badges">
          <span className="eco-badge eco-badge-muted">Payment history</span>
          {pendingCount > 0 && (
            <span className="eco-badge eco-badge-brand">{pendingCount} pending</span>
          )}
        </div>
        <h1 className="eco-page-title">Bills & Transactions</h1>
        <p className="eco-page-desc">View payment history, download receipts, and track transaction status.</p>
        <div className="flex flex-wrap gap-3 mt-4">
          <button type="button" onClick={() => navigate('/buy')} className="eco-btn-primary">
            <CreditCard className="w-4 h-4" /> Pay a bill
          </button>
          <button type="button" onClick={() => navigate('/accounts')} className="eco-btn-outline">
            Saved meters
          </button>
        </div>
      </div>

      <div className="grid sm:grid-cols-3 gap-4">
        <div className="eco-stat-card">
          <div className="eco-stat-icon"><Receipt className="w-5 h-5" /></div>
          <div>
            <p className="eco-stat-value balance-display">MWK {totalSpent.toLocaleString()}</p>
            <p className="eco-stat-label">Total paid</p>
          </div>
        </div>
        <div className="eco-stat-card">
          <div className="eco-stat-icon"><CheckCircle2 className="w-5 h-5" /></div>
          <div>
            <p className="eco-stat-value">{completedCount}</p>
            <p className="eco-stat-label">Completed</p>
          </div>
        </div>
        <div className="eco-stat-card">
          <div className="eco-stat-icon"><Clock className="w-5 h-5" /></div>
          <div>
            <p className="eco-stat-value">{pendingCount}</p>
            <p className="eco-stat-label">Pending</p>
          </div>
        </div>
      </div>

      <div className="eco-stepper">
        {SEGMENTS.map((seg, i) => (
          <Fragment key={seg.value}>
            <button
              type="button"
              className="eco-step"
              onClick={() => setStatusFilter(seg.value)}
            >
              <seg.icon className={`w-4 h-4 ${statusFilter === seg.value ? 'text-primary' : 'text-[var(--eco-muted)]'}`} />
              <span className={`eco-step-label ${statusFilter === seg.value ? 'active' : ''}`}>{seg.label}</span>
              <div className={`eco-step-bar w-full ${statusFilter === seg.value ? 'active' : ''}`} />
            </button>
            {i < SEGMENTS.length - 1 && <div className="flex-1 h-px bg-[var(--eco-border)] self-center mx-1 min-w-[1rem]" />}
          </Fragment>
        ))}
      </div>

      <div className="relative">
        <Search className="absolute left-3.5 top-1/2 -translate-y-1/2 w-4 h-4 text-[var(--eco-muted)]" />
        <input
          type="search"
          placeholder="Search by meter, provider, reference…"
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          className="eco-input !pl-10"
        />
      </div>

      {filtered.length > 0 ? (
        <div className="eco-list-card">
          {filtered.map((tx) => (
            <TransactionItem key={tx.id} transaction={tx} compact eco />
          ))}
        </div>
      ) : (
        <div className="eco-card text-center py-16 px-6">
          <div className="w-14 h-14 rounded-2xl bg-primary/10 flex items-center justify-center mx-auto mb-4">
            <Receipt className="w-7 h-7 text-primary opacity-60" />
          </div>
          <p className="font-semibold text-lg">No transactions found</p>
          <p className="text-sm text-[var(--eco-muted)] mt-1 max-w-sm mx-auto">
            {search || statusFilter !== 'all' ? 'Try adjusting your filters or search term.' : 'Your payment history will appear here after your first bill payment.'}
          </p>
          {!search && statusFilter === 'all' && (
            <button type="button" onClick={() => navigate('/buy')} className="eco-btn-primary mt-5">
              <CreditCard className="w-4 h-4" /> Pay a bill
            </button>
          )}
        </div>
      )}
    </motion.div>
  );
};

export default HistoryPage;
