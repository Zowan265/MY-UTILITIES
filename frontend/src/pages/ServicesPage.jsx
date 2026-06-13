/**
 * Services Page — Google Home rooms + provider grid
 */
import React, { useState, useEffect } from 'react';
import { useNavigate } from 'react-router-dom';
import { motion } from 'framer-motion';
import { Zap, Droplets, Tv, Receipt, Bookmark, QrCode, Activity, Building2 } from 'lucide-react';
import axios from 'axios';
import { API_URL } from '../config';

const SERVICE_META = {
  electricity: { icon: Zap, color: 'text-yellow-500', bg: 'bg-yellow-500/10', label: 'Electricity', chip: 'electricity' },
  water: { icon: Droplets, color: 'text-cyan-500', bg: 'bg-cyan-500/10', label: 'Water', chip: 'water' },
  tv: { icon: Tv, color: 'text-violet-500', bg: 'bg-violet-500/10', label: 'TV & Internet', chip: 'tv' },
  tax: { icon: Receipt, color: 'text-purple-500', bg: 'bg-purple-500/10', label: 'Tax', chip: 'tax' },
};

const QUICK_LINKS = [
  { icon: Bookmark, label: 'Saved Meters', path: '/accounts', color: 'text-primary', bg: 'bg-primary/10' },
  { icon: QrCode, label: 'QR Pay', path: '/qr', color: 'text-teal-500', bg: 'bg-teal-500/10' },
  { icon: Activity, label: 'Monitoring', path: '/monitoring', color: 'text-red-500', bg: 'bg-red-500/10' },
  { icon: Building2, label: 'Corporate', path: '/organization', color: 'text-indigo-500', bg: 'bg-indigo-500/10' },
];

export default function ServicesPage() {
  const navigate = useNavigate();
  const [providers, setProviders] = useState([]);
  const [loading, setLoading] = useState(true);
  const [segment, setSegment] = useState('pay');

  useEffect(() => {
    const fetchProviders = async () => {
      try {
        const token = localStorage.getItem('auth_token');
        const res = await axios.get(`${API_URL}/providers`, {
          headers: { Authorization: `Bearer ${token}` },
        });
        setProviders(res.data);
      } catch (e) {
        console.error(e);
      } finally {
        setLoading(false);
      }
    };
    fetchProviders();
  }, []);

  const grouped = providers.reduce((acc, p) => {
    const type = p.type || 'other';
    if (!acc[type]) acc[type] = [];
    acc[type].push(p);
    return acc;
  }, {});

  if (loading) {
    return (
      <div className="space-y-6">
        <div className="h-10 loading-shimmer rounded w-40" />
        <div className="h-24 loading-shimmer rounded-2xl" />
      </div>
    );
  }

  return (
    <motion.div initial={{ opacity: 0, y: 16 }} animate={{ opacity: 1, y: 0 }} className="space-y-6">
      <div>
        <h1 className="page-title">Services</h1>
        <p className="page-subtitle">Pay utilities & manage your accounts</p>
      </div>

      {/* Room chips — horizontal scroll */}
      <div className="flex gap-3 overflow-x-auto pb-2 snap-x scrollbar-hide">
        {Object.entries(grouped).map(([type, list]) => {
          const meta = SERVICE_META[type] || SERVICE_META.electricity;
          const Icon = meta.icon;
          return (
            <button
              key={type}
              type="button"
              onClick={() => navigate(`/buy?provider=${list[0]?.code || 'ESCOM'}`)}
              className={`room-chip snap-start ${meta.chip}`}
              data-testid={`service-card-${type}`}
            >
              <Icon className="w-7 h-7" />
              <div>
                <p className="font-bold text-sm">{meta.label}</p>
                <p className="text-xs opacity-80">Online</p>
              </div>
            </button>
          );
        })}
      </div>

      {/* Segment */}
      <div className="segment-pill">
        <button type="button" className={`segment-pill-btn ${segment === 'pay' ? 'active' : ''}`} onClick={() => setSegment('pay')}>
          Pay bills
        </button>
        <button type="button" className={`segment-pill-btn ${segment === 'tools' ? 'active' : ''}`} onClick={() => setSegment('tools')}>
          Tools
        </button>
      </div>

      {segment === 'pay' ? (
        Object.entries(grouped).map(([type, list]) => {
          const meta = SERVICE_META[type] || SERVICE_META.electricity;
          const Icon = meta.icon;
          return (
            <section key={type}>
              <h2 className="refero-section-title flex items-center gap-2">
                <Icon className={`w-5 h-5 ${meta.color}`} />
                {meta.label}
              </h2>
              <div className="grid grid-cols-2 sm:grid-cols-3 gap-3">
                {list.map((provider) => (
                  <button
                    key={provider.code}
                    type="button"
                    onClick={() => navigate(`/buy?provider=${provider.code}`)}
                    className="provider-grid-tile"
                    data-testid={`provider-${provider.code}`}
                  >
                    <div className={`w-12 h-12 rounded-xl ${meta.bg} flex items-center justify-center mb-2`}>
                      <Icon className={`w-6 h-6 ${meta.color}`} />
                    </div>
                    <p className="font-bold text-sm">{provider.name}</p>
                    <span className="status-pill status-success mt-2">Pay</span>
                  </button>
                ))}
              </div>
            </section>
          );
        })
      ) : (
        <section>
          <h2 className="refero-section-title">Quick tools</h2>
          <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
            {QUICK_LINKS.map((link) => (
              <button
                key={link.path}
                type="button"
                onClick={() => navigate(link.path)}
                className="provider-grid-tile"
              >
                <div className={`w-12 h-12 rounded-xl ${link.bg} flex items-center justify-center mb-2`}>
                  <link.icon className={`w-6 h-6 ${link.color}`} />
                </div>
                <p className="font-bold text-sm">{link.label}</p>
              </button>
            ))}
          </div>
        </section>
      )}
    </motion.div>
  );
}
