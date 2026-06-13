/**
 * Layout — EcoCare-inspired admin shell with purple gradient accents
 */
import React, { useState } from 'react';
import { useNavigate, useLocation } from 'react-router-dom';
import { motion, AnimatePresence } from 'framer-motion';
import {
  Home, Layers, Receipt, HeadphonesIcon, User, Shield, LogOut, Menu, Zap,
  CreditCard, Sparkles, Activity, Users, Wallet, MoreHorizontal, Search
} from 'lucide-react';
import { useAuth } from '../contexts/AuthContext';
import NotificationsDropdown from './NotificationsDropdown';
import ThemeToggle from './ThemeToggle';

const Layout = ({ children }) => {
  const { user, logout } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();
  const [mobileMenuOpen, setMobileMenuOpen] = useState(false);
  const [searchQuery, setSearchQuery] = useState('');

  const primaryNav = [
    { path: '/', icon: Home, label: 'Home' },
    { path: '/services', icon: Layers, label: 'Services' },
    { path: '/bills', icon: Receipt, label: 'Bills' },
    { path: '/requests', icon: HeadphonesIcon, label: 'Requests' },
    { path: '/profile', icon: User, label: 'Settings' },
  ];

  const moreNav = [
    { path: '/buy', icon: CreditCard, label: 'Buy Token' },
    { path: '/smart', icon: Sparkles, label: 'Smart Automation' },
    { path: '/subscriptions', icon: Layers, label: 'Subscriptions' },
    { path: '/monitoring', icon: Activity, label: 'Monitoring' },
    { path: '/organization', icon: Users, label: 'Corporate' },
    { path: '/accounts', icon: Wallet, label: 'Saved Meters' },
    { path: '/features', icon: MoreHorizontal, label: 'Malawi Features' },
  ];

  const sidebarNav = [...primaryNav, ...moreNav];
  if (user?.is_admin) {
    sidebarNav.push({ path: '/admin', icon: Shield, label: 'Admin' });
  }

  const isActive = (path) => {
    if (path === '/') return location.pathname === '/';
    return location.pathname === path || location.pathname.startsWith(`${path}/`);
  };

  const handleSearch = (e) => {
    e.preventDefault();
    const q = searchQuery.trim().toLowerCase();
    if (!q) return;
    if (q.includes('bill') || q.includes('history') || q.includes('transaction')) navigate('/bills');
    else if (q.includes('pay') || q.includes('buy') || q.includes('token')) navigate('/buy');
    else if (q.includes('service')) navigate('/services');
    else if (q.includes('setting') || q.includes('profile')) navigate('/profile');
    else navigate('/bills');
    setSearchQuery('');
  };

  const initials = (user?.full_name || 'U')
    .trim()
    .split(' ')
    .filter(Boolean)
    .map((p) => p[0])
    .join('')
    .slice(0, 2)
    .toUpperCase();

  return (
    <div className="eco-page min-h-screen flex">
      {/* Desktop Sidebar */}
      <aside className="eco-sidebar hidden md:flex fixed left-0 top-0 bottom-0 w-64 flex-col z-20">
        <div className="p-5 border-b border-[var(--eco-border)]">
          <div className="eco-sidebar-brand">
            <div className="eco-sidebar-logo">
              <Zap className="w-5 h-5" />
            </div>
            <div>
              <h1 className="font-bold text-foreground tracking-tight text-sm">SmartPay</h1>
              <span className="eco-badge eco-badge-muted text-[10px] !py-0.5">Utilities</span>
            </div>
          </div>
        </div>

        <nav className="flex-1 p-3 space-y-0.5 overflow-y-auto">
          <p className="px-3 py-2 text-[10px] font-bold uppercase tracking-widest text-[var(--eco-muted)]">Main</p>
          {primaryNav.map((item) => (
            <button
              key={item.path}
              type="button"
              onClick={() => navigate(item.path)}
              className={`eco-nav-item ${isActive(item.path) ? 'active' : ''}`}
              data-testid={`nav-${item.label.toLowerCase()}`}
            >
              <item.icon className="w-[18px] h-[18px]" />
              {item.label}
            </button>
          ))}
          <p className="px-3 pt-4 pb-2 text-[10px] font-bold uppercase tracking-widest text-[var(--eco-muted)]">More</p>
          {moreNav.map((item) => (
            <button
              key={item.path}
              type="button"
              onClick={() => navigate(item.path)}
              className={`eco-nav-item ${isActive(item.path) ? 'active' : ''}`}
            >
              <item.icon className="w-[18px] h-[18px]" />
              {item.label}
            </button>
          ))}
          {user?.is_admin && (
            <button
              type="button"
              onClick={() => navigate('/admin')}
              className={`eco-nav-item ${isActive('/admin') ? 'active' : ''}`}
            >
              <Shield className="w-[18px] h-[18px]" />
              Admin
            </button>
          )}
        </nav>

        <div className="p-4 border-t border-[var(--eco-border)]">
          <div className="eco-card eco-card-padded !p-3 flex items-center gap-3 mb-3">
            <div className="eco-sidebar-logo !w-9 !h-9 !text-xs !rounded-lg">{initials}</div>
            <div className="flex-1 min-w-0">
              <p className="text-sm font-semibold truncate">{user?.full_name || 'User'}</p>
              <p className="text-xs text-[var(--eco-muted)] truncate">{user?.phone}</p>
            </div>
          </div>
          <button
            type="button"
            onClick={logout}
            className="eco-btn-outline w-full !py-2 !text-sm text-red-500 !border-red-200 hover:!bg-red-50 dark:hover:!bg-red-950/30"
            data-testid="logout-btn"
          >
            <LogOut className="w-4 h-4" /> Logout
          </button>
        </div>
      </aside>

      <div className="flex-1 md:ml-64 flex flex-col min-h-screen">
        <header className="eco-topbar hidden md:flex fixed top-0 left-64 right-0 h-14 z-30 px-6 items-center gap-4">
          <form onSubmit={handleSearch} className="eco-search">
            <Search className="w-4 h-4 text-[var(--eco-muted)] shrink-0" />
            <input
              type="search"
              placeholder="Search bills, meters, services…"
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
            />
          </form>
          <button
            type="button"
            onClick={() => navigate('/buy')}
            className="eco-btn-primary !py-2 !text-sm shrink-0"
          >
            <Zap className="w-4 h-4" /> Quick Pay
          </button>
          <div className="flex items-center gap-1 ml-auto">
            <ThemeToggle />
            <NotificationsDropdown />
          </div>
        </header>

        <header className="eco-topbar md:hidden fixed top-0 left-0 right-0 h-14 z-40 px-4 flex items-center justify-between">
          <div className="flex items-center gap-2.5">
            <div className="eco-sidebar-logo !w-8 !h-8 !rounded-lg">
              <Zap className="w-4 h-4" />
            </div>
            <h1 className="font-bold tracking-tight text-sm">SmartPay</h1>
          </div>
          <div className="flex items-center gap-0.5">
            <ThemeToggle />
            <NotificationsDropdown />
            <button type="button" onClick={() => setMobileMenuOpen(!mobileMenuOpen)} className="p-2 rounded-lg hover:bg-muted" aria-label="Open menu">
              <Menu className="w-5 h-5" />
            </button>
          </div>
        </header>

        <AnimatePresence>
          {mobileMenuOpen && (
            <motion.div
              initial={{ opacity: 0 }}
              animate={{ opacity: 1 }}
              exit={{ opacity: 0 }}
              className="md:hidden fixed inset-0 bg-black/60 z-50"
              onClick={() => setMobileMenuOpen(false)}
            >
              <motion.div
                initial={{ x: '100%' }}
                animate={{ x: 0 }}
                exit={{ x: '100%' }}
                transition={{ type: 'spring', damping: 25 }}
                className="absolute right-0 top-0 bottom-0 w-72 eco-sidebar overflow-y-auto"
                onClick={(e) => e.stopPropagation()}
              >
                <div className="p-4 border-b border-[var(--eco-border)]">
                  <p className="font-semibold">{user?.full_name || 'User'}</p>
                  <p className="text-sm text-[var(--eco-muted)]">{user?.phone}</p>
                </div>
                <nav className="p-3 space-y-0.5">
                  {sidebarNav.map((item) => (
                    <button
                      key={item.path}
                      type="button"
                      onClick={() => { navigate(item.path); setMobileMenuOpen(false); }}
                      className={`eco-nav-item ${isActive(item.path) ? 'active' : ''}`}
                    >
                      <item.icon className="w-[18px] h-[18px]" /> {item.label}
                    </button>
                  ))}
                </nav>
                <div className="p-4 border-t border-[var(--eco-border)]">
                  <button type="button" onClick={logout} className="eco-btn-outline w-full !text-red-500">
                    <LogOut className="w-4 h-4" /> Logout
                  </button>
                </div>
              </motion.div>
            </motion.div>
          )}
        </AnimatePresence>

        <div className="fab-pay-wrap md:hidden">
          <button type="button" className="fab-pay-btn" onClick={() => navigate('/buy')} aria-label="Quick pay">
            <Zap className="w-7 h-7" />
          </button>
          <span className="fab-pay-label">Pay</span>
        </div>

        <div className="floating-nav-wrap md:hidden">
          <nav className="floating-nav" aria-label="Main navigation">
            {primaryNav.map((item) => (
              <button
                key={item.path}
                type="button"
                onClick={() => navigate(item.path)}
                className={`floating-nav-item ${isActive(item.path) ? 'active' : ''}`}
              >
                <item.icon className="w-5 h-5" strokeWidth={isActive(item.path) ? 2.5 : 2} />
                <span>{item.label === 'Settings' ? 'Profile' : item.label}</span>
              </button>
            ))}
          </nav>
        </div>

        <main className="eco-app-content flex-1 pt-14 main-content-mobile md:pb-0">
          <div className="p-4 md:p-8 max-w-6xl mx-auto">{children}</div>
        </main>
      </div>
    </div>
  );
};

export default Layout;
