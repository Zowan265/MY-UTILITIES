import React, { useState, useEffect } from 'react';
import { CONTACT_EMAIL, SITE_URL, API_URL } from '../config';
import { useNavigate } from 'react-router-dom';
import { motion } from 'framer-motion';
import {
  Zap, Droplets, Tv, Receipt, Shield, Clock, Smartphone, Bell, FileText,
  Play, Users, Phone, ChevronRight, Activity, Sparkles, Building2,
  CreditCard, CheckCircle2, Globe, Monitor, HelpCircle, BarChart3,
  Lightbulb, AlertCircle, Home, MapPin
} from 'lucide-react';
import axios from 'axios';
import { useAuth } from '../contexts/AuthContext';
import PhoneMockup3D from './landing/PhoneMockup3D';
import {
  Accordion,
  AccordionContent,
  AccordionItem,
  AccordionTrigger,
} from './ui/accordion';

const iconForProvider = (providerCode) => {
  if (providerCode === 'ESCOM') return Zap;
  if (['DSTV', 'GOTV'].includes(providerCode)) return Tv;
  return Droplets;
};

const formatTxTime = (isoString) => {
  if (!isoString) return '';
  const date = new Date(isoString);
  if (Number.isNaN(date.getTime())) return '';
  const now = new Date();
  const startOfDay = (d) => new Date(d.getFullYear(), d.getMonth(), d.getDate());
  const dayDiff = Math.round((startOfDay(now) - startOfDay(date)) / 86400000);
  if (dayDiff === 0) return `Today, ${date.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' })}`;
  if (dayDiff === 1) return 'Yesterday';
  return date.toLocaleDateString([], { month: 'short', day: 'numeric' });
};

const fadeUp = {
  initial: { opacity: 0, y: 24 },
  whileInView: { opacity: 1, y: 0 },
  viewport: { once: true, margin: '-40px' },
  transition: { duration: 0.45, ease: 'easeOut' },
};

const LandingPage = () => {
  const navigate = useNavigate();
  const { user } = useAuth();
  const firstName = user?.full_name ? user.full_name.split(' ')[0] : null;
  const [stats, setStats] = useState(null);

  useEffect(() => {
    if (!user) { setStats(null); return; }
    let active = true;
    const fetchStats = async () => {
      try {
        const token = localStorage.getItem('auth_token');
        const response = await axios.get(`${API_URL}/dashboard/stats`, {
          headers: { Authorization: `Bearer ${token}` },
        });
        if (active) setStats(response.data);
      } catch (error) {
        console.error('Failed to fetch dashboard stats:', error);
      }
    };
    fetchStats();
    return () => { active = false; };
  }, [user]);

  const placeholderTransactions = [
    { icon: Zap, name: 'ESCOM', time: 'Today, 10:30 AM', amount: '-MWK 15,000' },
    { icon: Droplets, name: 'LWB', time: 'Yesterday', amount: '-MWK 8,500' },
    { icon: Tv, name: 'DStv', time: 'Mar 28', amount: '-MWK 45,000' },
  ];

  const mockupBalance = stats
    ? `MWK ${(stats.total_spent || 0).toLocaleString()}`
    : 'MWK 125,000';

  const mockupTransactions = stats?.recent_transactions?.length
    ? stats.recent_transactions.slice(0, 3).map((tx) => ({
        icon: iconForProvider(tx.provider_code),
        name: tx.provider_code,
        time: formatTxTime(tx.created_at),
        amount: `-MWK ${(tx.amount || 0).toLocaleString()}`,
      }))
    : placeholderTransactions;

  const services = [
    { icon: Zap, title: 'Electricity', description: 'Buy prepaid electricity tokens instantly. Get your meter units delivered to your phone in seconds.', providers: ['ESCOM'], color: 'bg-yellow-100 text-yellow-600 dark:bg-yellow-500/15 dark:text-yellow-500' },
    { icon: Droplets, title: 'Water', description: 'Pay your water bills easily. Support for all major water boards across Malawi.', providers: ['LWB', 'BWB', 'NRWB'], color: 'bg-cyan-100 text-cyan-600 dark:bg-cyan-500/15 dark:text-cyan-400' },
    { icon: Tv, title: 'TV Subscriptions', description: 'Renew your DStv or GOtv subscription anytime. Never miss your favorite shows.', providers: ['DStv', 'GOtv'], color: 'bg-blue-100 text-blue-600 dark:bg-blue-500/15 dark:text-blue-400' },
    { icon: Receipt, title: 'Tax & More', description: 'Pay MRA tax via TPIN. Insurance premiums and more utility services coming soon.', providers: ['MRA'], color: 'bg-purple-100 text-purple-600 dark:bg-purple-500/15 dark:text-purple-400' },
  ];

  const malawiFeatures = [
    { icon: CreditCard, title: 'Multi-Utility Payments in One Place', description: 'Pay ESCOM, water boards, and TV subscriptions from a single app — no switching between providers.', path: user ? '/buy' : '/register' },
    { icon: Bell, title: 'Smart Bill Reminders', description: 'Get notified before bills are due or when your meter balance runs low. Never get disconnected unexpectedly.', path: user ? '/features?tab=reminders' : '/register' },
    { icon: Users, title: 'Family Utility Management', description: 'Manage household meters together. Add family members, set budgets, and track shared spending.', path: user ? '/features?tab=family' : '/register' },
    { icon: BarChart3, title: 'Usage Analytics', description: 'Track consumption trends, compare months, and understand where your utility money goes.', path: user ? '/insights' : '/register' },
    { icon: Lightbulb, title: 'AI Cost-Saving Suggestions', description: 'Personalized tips to reduce your bills based on your usage patterns and spending history.', path: user ? '/smart' : '/register' },
    { icon: AlertCircle, title: 'Emergency Credit', description: 'Utility advance paid from PayChangu instantly. Repay within 21 days — or automatically on your next purchase.', path: user ? '/features?tab=emergency' : '/register' },
    { icon: Building2, title: 'Business Utility Dashboard', description: 'Corporate accounts for managing multiple meters, team access, and consolidated billing.', path: user ? '/organization' : '/register' },
    { icon: MapPin, title: 'Community Reporting', description: 'Report outages, leaks, and meter faults in your area. See what neighbors are reporting too.', path: user ? '/features?tab=community' : '/register' },
    { icon: Home, title: 'Landlord & Tenant Features', description: 'Property managers add units and meters, invite tenants, and send utility bills directly.', path: user ? '/features?tab=landlord' : '/register' },
  ];

  const features = [
    { icon: Zap, title: 'Instant Delivery', description: 'Get your tokens and confirmations delivered instantly to your phone.' },
    { icon: Shield, title: 'Secure Payments', description: 'Bank-level encryption protects all your transactions and personal data.' },
    { icon: Clock, title: '24/7 Available', description: 'Pay your bills anytime, anywhere. No queues, no waiting.' },
    { icon: Smartphone, title: 'Save Meters', description: 'Save your meter numbers for quick payments. One tap and done.' },
    { icon: Bell, title: 'Smart Reminders', description: 'Get notified before your subscriptions expire. Never get disconnected.' },
    { icon: FileText, title: 'PDF Receipts', description: 'Download official receipts for all your payments. Keep your records organized.' },
  ];

  const howItWorks = [
    { step: '01', title: 'Create your account', description: 'Sign up with your phone or email in under a minute. Set a secure PIN to protect your account.', icon: Users },
    { step: '02', title: 'Choose a service', description: 'Select electricity, water, TV, or subscriptions. Enter your meter or account number — or pick a saved one.', icon: CreditCard },
    { step: '03', title: 'Pay & receive instantly', description: 'Complete payment via mobile money. Your token or receipt arrives on-screen and by SMS within seconds.', icon: CheckCircle2 },
  ];

  const platforms = [
    { icon: Globe, title: 'Web Dashboard', description: 'Full-featured browser experience for home and office. Manage meters, history, and corporate accounts.', cta: 'Open Web App', path: '/login' },
    { icon: Smartphone, title: 'Mobile App', description: 'Native iOS and Android apps with biometrics, push alerts, and offline-ready demo mode.', cta: 'Get the App', path: '/register' },
    { icon: Activity, title: 'Live Monitoring', description: 'Track meter usage, set low-balance alerts, and view consumption trends in real time.', cta: user ? '/monitoring' : '/register', path: user ? '/monitoring' : '/register' },
    { icon: Sparkles, title: 'Smart Assistant', description: 'AI-powered insights, spending forecasts, and automation rules to optimize your utility costs.', cta: user ? '/smart' : '/register', path: user ? '/smart' : '/register' },
  ];

  const testimonials = [
    { name: 'Grace Mwale', role: 'Small Business Owner, Lilongwe', quote: 'I used to queue at ESCOM every month. SmartPay delivers my tokens in seconds — it has completely changed how I run my shop.', rating: 5 },
    { name: 'James Phiri', role: 'Property Manager', quote: 'Managing 12 rental meters was a nightmare. Saved accounts and corporate billing saved me hours every week.', rating: 5 },
    { name: 'Chisomo Banda', role: 'Student, Blantyre', quote: 'Renewing DStv at midnight when my package expired? Done in two taps. The app is simple and reliable.', rating: 5 },
  ];

  const faqs = [
    { q: 'Which utility providers are supported?', a: 'We support ESCOM prepaid electricity, major water boards (LWB, BWB, NRWB), DStv, GOtv, and MRA tax payments via TPIN.' },
    { q: 'How do I receive my electricity token?', a: 'After a successful payment, your token appears immediately in the app and is sent to your registered phone number via SMS. You can also download a PDF receipt.' },
    { q: 'Is my payment information secure?', a: 'Yes. All payments are processed through PayChangu with bank-grade encryption. We never store your mobile money PIN.' },
    { q: 'Can I use SmartPay for my business?', a: 'Absolutely. Our Corporate dashboard lets organizations manage multiple meters, team access, and consolidated billing history.' },
    { q: 'What if a payment fails?', a: 'Failed transactions are marked in your history. Funds are not deducted. Contact support at 0994123079 or email us for assistance within 24 hours.' },
  ];

  const statHighlights = [
    { value: '50K+', label: 'Active Users' },
    { value: 'MWK 2B+', label: 'Transactions' },
    { value: '99.9%', label: 'Uptime' },
  ];

  const impactStats = [
    { icon: Users, value: '50K+', label: 'Active Members', trend: '+12%' },
    { icon: CreditCard, value: '2M+', label: 'Bills Paid', trend: '+8%' },
    { icon: Zap, value: '4', label: 'Utility Types', trend: 'ESCOM · Water · TV · Tax' },
    { icon: Shield, value: '99.9%', label: 'Uptime', trend: 'Always on' },
    { icon: Clock, value: '<30s', label: 'Avg. Delivery', trend: 'Instant tokens' },
    { icon: Building2, value: '500+', label: 'Businesses', trend: 'Corporate billing' },
  ];

  const trustItems = ['PayChangu Payments', '256-bit SSL', '24/7 Support', 'Made in Malawi'];

  const handlePhoneAction = (provider) => {
    navigate(user ? `/buy?provider=${provider}` : '/register');
  };

  const navLinks = [
    { href: '#services', label: 'Services' },
    { href: '#how-it-works', label: 'How It Works' },
    { href: '#malawi-features', label: 'Features' },
    { href: '#faq', label: 'FAQ' },
    { href: '#about', label: 'About' },
  ];

  return (
    <div className="eco-page landing-page">
      {/* Navigation */}
      <nav className="fixed top-0 left-0 right-0 bg-white/95 dark:bg-card/95 backdrop-blur-md border-b border-[var(--eco-border)] z-50">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
          <div className="flex justify-between items-center h-16">
            <div className="flex items-center gap-3 cursor-pointer" onClick={() => window.scrollTo({ top: 0, behavior: 'smooth' })}>
              <div className="eco-sidebar-logo !w-10 !h-10">
                <Zap className="w-5 h-5" />
              </div>
              <span className="font-bold text-lg tracking-tight">SmartPay Utilities</span>
            </div>
            <div className="hidden md:flex items-center gap-6">
              {navLinks.map((link) => (
                <a key={link.href} href={link.href} className="text-[var(--eco-muted)] hover:text-foreground transition-colors text-sm font-medium cursor-pointer">
                  {link.label}
                </a>
              ))}
              <button onClick={() => navigate('/login')} className="eco-btn-outline !py-2 !text-sm">
                Login
              </button>
              <button onClick={() => navigate('/register')} className="eco-btn-primary !py-2 !text-sm">
                Get Started
              </button>
            </div>
            <div className="md:hidden flex gap-2">
              <button onClick={() => navigate('/login')} className="eco-btn-outline !py-1.5 !px-3 !text-sm">Login</button>
              <button onClick={() => navigate('/register')} className="eco-btn-primary !py-1.5 !px-3 !text-sm">Sign Up</button>
            </div>
          </div>
        </div>
      </nav>

      {/* Hero */}
      <section className="pt-24 pb-16 px-4 sm:px-6 lg:px-8 overflow-hidden" style={{ background: 'var(--brand-gradient-soft)' }}>
        <div className="max-w-7xl mx-auto">
          <div className="grid lg:grid-cols-2 gap-12 items-center">
            <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} transition={{ duration: 0.6 }}>
              <div className="flex flex-wrap gap-2 mb-5">
                <span className="eco-badge eco-badge-brand">Malawi&apos;s #1 Utility Platform</span>
                <span className="eco-badge eco-badge-muted">PayChangu secure</span>
              </div>
              <h1 className="eco-split-title mb-5">
                Pay Your <span className="accent">Utility Bills</span> in Seconds
              </h1>
              <p className="text-lg text-[var(--eco-muted)] mb-8 max-w-lg leading-relaxed">
                Buy electricity tokens, pay water bills, renew TV subscriptions — all from one app. Fast, secure, and convenient.
              </p>
              <div className="flex flex-wrap gap-3 mb-10">
                <button onClick={() => navigate('/register')} className="eco-btn-primary !px-6 !py-3">
                  <Zap className="w-5 h-5" /> Get Started Free
                </button>
                <a href="#how-it-works" className="eco-btn-outline !px-6 !py-3 flex items-center gap-2 cursor-pointer">
                  <Play className="w-5 h-5" /> See How It Works
                </a>
              </div>
              <div className="eco-impact-bar">
                {statHighlights.map((stat, i) => (
                  <motion.div key={i} initial={{ opacity: 0, y: 10 }} animate={{ opacity: 1, y: 0 }} transition={{ delay: 0.3 + i * 0.1 }} className="eco-glass-stat !bg-white/80 dark:!bg-card/80">
                    <p className="text-xl font-extrabold text-primary">{stat.value}</p>
                    <p className="text-xs text-[var(--eco-muted)] mt-0.5">{stat.label}</p>
                  </motion.div>
                ))}
              </div>
            </motion.div>
            <PhoneMockup3D
              firstName={firstName}
              balance={mockupBalance}
              transactions={mockupTransactions}
              onActionClick={handlePhoneAction}
            />
          </div>
        </div>
      </section>

      {/* Trust bar */}
      <section className="border-y border-[var(--eco-border)] bg-white dark:bg-card py-5 px-4">
        <div className="max-w-7xl mx-auto flex flex-wrap justify-center gap-6 sm:gap-10">
          {trustItems.map((item) => (
            <div key={item} className="flex items-center gap-2 text-sm font-medium text-[var(--eco-muted)]">
              <CheckCircle2 className="w-4 h-4 text-primary shrink-0" />
              {item}
            </div>
          ))}
        </div>
      </section>

      {/* Impact stats */}
      <section className="py-20 px-4 sm:px-6 lg:px-8 bg-[var(--eco-surface)]">
        <div className="max-w-7xl mx-auto">
          <motion.div {...fadeUp} className="text-center mb-12">
            <h2 className="eco-split-title mb-4">
              Real <span className="accent">Platform Impact</span>
            </h2>
            <p className="text-[var(--eco-muted)] max-w-2xl mx-auto">
              Trusted by households and businesses across Malawi for fast, reliable utility payments.
            </p>
          </motion.div>
          <div className="grid sm:grid-cols-2 lg:grid-cols-3 gap-4">
            {impactStats.map((stat, index) => (
              <motion.div key={index} {...fadeUp} transition={{ delay: index * 0.06 }} className="eco-stat-card">
                <div className="eco-stat-icon"><stat.icon className="w-5 h-5" /></div>
                <div>
                  <p className="eco-stat-value">{stat.value}</p>
                  <p className="eco-stat-label">{stat.label}</p>
                  <p className="eco-stat-trend">{stat.trend}</p>
                </div>
              </motion.div>
            ))}
          </div>
        </div>
      </section>

      {/* Services */}
      <section id="services" className="py-20 px-4 sm:px-6 lg:px-8">
        <div className="max-w-7xl mx-auto">
          <motion.div {...fadeUp} className="text-center mb-12">
            <span className="eco-badge eco-badge-brand mb-4">Services</span>
            <h2 className="eco-split-title mb-4">
              All Your <span className="accent">Utilities</span>, One Platform
            </h2>
            <p className="text-[var(--eco-muted)] max-w-2xl mx-auto">
              Pay for electricity, water, TV subscriptions and more with just a few taps.
            </p>
          </motion.div>
          <div className="grid sm:grid-cols-2 lg:grid-cols-4 gap-4">
            {services.map((service, index) => (
              <motion.div
                key={index}
                {...fadeUp}
                transition={{ delay: index * 0.08, duration: 0.45 }}
                className="eco-card eco-card-padded group hover:border-primary/30 transition-all cursor-pointer"
                whileHover={{ y: -3 }}
              >
                <div className={`w-12 h-12 ${service.color} rounded-xl flex items-center justify-center mb-4 group-hover:scale-105 transition-transform`}>
                  <service.icon className="w-6 h-6" />
                </div>
                <h3 className="text-base font-bold mb-2">{service.title}</h3>
                <p className="text-[var(--eco-muted)] text-sm mb-4 leading-relaxed">{service.description}</p>
                <div className="flex flex-wrap gap-1.5">
                  {service.providers.map((p, i) => (
                    <span key={i} className="eco-badge eco-badge-muted !text-[10px]">{p}</span>
                  ))}
                </div>
              </motion.div>
            ))}
          </div>
        </div>
      </section>

      {/* How it works */}
      <section id="how-it-works" className="py-20 px-4 sm:px-6 lg:px-8 bg-[var(--eco-surface)]">
        <div className="max-w-7xl mx-auto">
          <motion.div {...fadeUp} className="text-center mb-16">
            <span className="section-badge mb-4">How It Works</span>
            <h2 className="text-3xl sm:text-4xl font-extrabold mb-4">Three Steps to Pay Any Bill</h2>
            <p className="text-lg text-muted-foreground max-w-2xl mx-auto">No paperwork. No queues. Just tap, pay, and go.</p>
          </motion.div>
          <div className="grid md:grid-cols-3 gap-8 relative">
            <div className="hidden md:block absolute top-16 left-[20%] right-[20%] h-0.5 bg-gradient-to-r from-transparent via-primary/30 to-transparent" aria-hidden />
            {howItWorks.map((item, index) => (
              <motion.div
                key={index}
                {...fadeUp}
                transition={{ delay: index * 0.12 }}
                className="relative eco-card eco-card-padded !p-8 text-center hover:border-primary/25 transition-all duration-300"
              >
                <div className="w-14 h-14 bg-primary/10 rounded-2xl flex items-center justify-center mx-auto mb-4">
                  <item.icon className="w-7 h-7 text-primary" />
                </div>
                <span className="text-4xl font-extrabold text-primary/20 absolute top-4 right-6">{item.step}</span>
                <h3 className="text-lg font-bold mb-2">{item.title}</h3>
                <p className="text-muted-foreground text-sm">{item.description}</p>
              </motion.div>
            ))}
          </div>
        </div>
      </section>

      {/* Platform / full application */}
      <section id="platform" className="py-20 px-4 sm:px-6 lg:px-8">
        <div className="max-w-7xl mx-auto">
          <motion.div {...fadeUp} className="text-center mb-16">
            <span className="section-badge mb-4">Full Platform</span>
            <h2 className="text-3xl sm:text-4xl font-extrabold mb-4">Web, Mobile & Smart Tools</h2>
            <p className="text-lg text-muted-foreground max-w-2xl mx-auto">
              One account across every device. Everything you need to manage utilities professionally.
            </p>
          </motion.div>
          <div className="grid sm:grid-cols-2 gap-6">
            {platforms.map((plat, index) => (
              <motion.div
                key={index}
                {...fadeUp}
                transition={{ delay: index * 0.08 }}
                className="group bg-card border border-border/50 rounded-2xl p-6 flex gap-5 hover:border-primary/40 hover:shadow-lg transition-all duration-300 cursor-pointer"
                onClick={() => navigate(plat.path)}
              >
                <div className="w-14 h-14 shrink-0 bg-gradient-to-br from-primary/20 to-purple-500/20 rounded-xl flex items-center justify-center group-hover:scale-105 transition-transform">
                  <plat.icon className="w-7 h-7 text-primary" />
                </div>
                <div className="flex-1">
                  <h3 className="text-lg font-bold mb-1">{plat.title}</h3>
                  <p className="text-muted-foreground text-sm mb-3">{plat.description}</p>
                  <span className="text-primary text-sm font-semibold flex items-center gap-1 group-hover:gap-2 transition-all">
                    {plat.cta} <ChevronRight className="w-4 h-4" />
                  </span>
                </div>
              </motion.div>
            ))}
          </div>
        </div>
      </section>

      {/* Malawi Feature Roadmap */}
      <section id="malawi-features" className="py-20 px-4 sm:px-6 lg:px-8">
        <div className="max-w-7xl mx-auto">
          <motion.div {...fadeUp} className="text-center mb-16">
            <span className="section-badge mb-4">Built for Malawi</span>
            <h2 className="text-3xl sm:text-4xl font-extrabold mb-4">Utility Management Application Features</h2>
            <p className="text-lg text-muted-foreground max-w-2xl mx-auto">Everything Malawian households and businesses need to manage utilities — in one platform.</p>
          </motion.div>
          <div className="grid sm:grid-cols-2 lg:grid-cols-3 gap-6">
            {malawiFeatures.map((feature, index) => (
              <motion.button
                key={index}
                {...fadeUp}
                transition={{ delay: index * 0.05 }}
                onClick={() => navigate(feature.path)}
                className="text-left eco-card eco-card-padded hover:border-primary/30 transition-all group"
              >
                <div className="w-12 h-12 bg-gradient-to-br from-primary to-purple-400 rounded-xl flex items-center justify-center mb-4 shadow-lg shadow-primary/20 group-hover:scale-105 transition-transform">
                  <feature.icon className="w-6 h-6 text-white" />
                </div>
                <h3 className="text-base font-bold mb-2 group-hover:text-primary transition-colors">{feature.title}</h3>
                <p className="text-muted-foreground text-sm leading-relaxed">{feature.description}</p>
              </motion.button>
            ))}
          </div>
        </div>
      </section>

      {/* Features */}
      <section id="features" className="py-20 px-4 sm:px-6 lg:px-8 bg-gradient-to-b from-background to-purple-50 dark:to-purple-950/20">
        <div className="max-w-7xl mx-auto">
          <motion.div {...fadeUp} className="text-center mb-16">
            <span className="section-badge mb-4">Features</span>
            <h2 className="text-3xl sm:text-4xl font-extrabold mb-4">Why Choose SmartPay Utilities?</h2>
            <p className="text-lg text-muted-foreground max-w-2xl mx-auto">Built for Malawians, designed for simplicity, powered by security.</p>
          </motion.div>
          <div className="grid sm:grid-cols-2 lg:grid-cols-3 gap-8">
            {features.map((feature, index) => (
              <motion.div key={index} {...fadeUp} transition={{ delay: index * 0.06 }} className="text-center p-6">
                <div className="w-16 h-16 bg-gradient-to-br from-primary to-purple-400 rounded-2xl flex items-center justify-center mx-auto mb-4 shadow-lg shadow-primary/20">
                  <feature.icon className="w-8 h-8 text-white" />
                </div>
                <h3 className="text-lg font-bold mb-2">{feature.title}</h3>
                <p className="text-muted-foreground text-sm">{feature.description}</p>
              </motion.div>
            ))}
          </div>
        </div>
      </section>

      {/* Testimonials */}
      <section className="py-20 px-4 sm:px-6 lg:px-8">
        <div className="max-w-7xl mx-auto">
          <motion.div {...fadeUp} className="text-center mb-16">
            <span className="section-badge mb-4">Testimonials</span>
            <h2 className="text-3xl sm:text-4xl font-extrabold mb-4">Trusted by Thousands</h2>
          </motion.div>
          <div className="grid md:grid-cols-3 gap-6">
            {testimonials.map((t, index) => (
              <motion.div
                key={index}
                {...fadeUp}
                transition={{ delay: index * 0.1 }}
                className="eco-card eco-card-padded"
              >
                <div className="flex gap-1 mb-4">
                  {Array.from({ length: t.rating }).map((_, i) => (
                    <span key={i} className="text-yellow-400 text-lg">★</span>
                  ))}
                </div>
                <p className="text-muted-foreground text-sm mb-6 leading-relaxed">&ldquo;{t.quote}&rdquo;</p>
                <div>
                  <p className="font-semibold">{t.name}</p>
                  <p className="text-xs text-muted-foreground">{t.role}</p>
                </div>
              </motion.div>
            ))}
          </div>
        </div>
      </section>

      {/* FAQ */}
      <section id="faq" className="py-20 px-4 sm:px-6 lg:px-8 bg-muted/20">
        <div className="max-w-3xl mx-auto">
          <motion.div {...fadeUp} className="text-center mb-12">
            <span className="section-badge mb-4">FAQ</span>
            <h2 className="text-3xl sm:text-4xl font-extrabold mb-4">Frequently Asked Questions</h2>
          </motion.div>
          <motion.div {...fadeUp}>
            <Accordion type="single" collapsible className="space-y-3">
              {faqs.map((faq, i) => (
                <AccordionItem key={i} value={`faq-${i}`} className="eco-card !rounded-xl px-4 border-0">
                  <AccordionTrigger className="text-left font-semibold hover:no-underline py-4">
                    <span className="flex items-center gap-2">
                      <HelpCircle className="w-4 h-4 text-primary shrink-0" />
                      {faq.q}
                    </span>
                  </AccordionTrigger>
                  <AccordionContent className="text-muted-foreground text-sm pb-4">{faq.a}</AccordionContent>
                </AccordionItem>
              ))}
            </Accordion>
          </motion.div>
        </div>
      </section>

      {/* Newsletter */}
      <section className="eco-newsletter">
        <div className="max-w-7xl mx-auto flex flex-col md:flex-row md:items-center md:justify-between gap-6">
          <div className="text-white">
            <h2 className="text-xl font-extrabold mb-1">Join Our Utility Newsletter</h2>
            <p className="text-white/75 text-sm">Get updates on new services, bill reminders, and platform features.</p>
          </div>
          <form className="flex gap-2 w-full md:w-auto" onSubmit={(e) => e.preventDefault()}>
            <input type="email" placeholder="Enter your email" className="flex-1 md:w-64 px-4 py-2.5 rounded-xl bg-white/10 border border-white/20 text-white placeholder:text-white/50 text-sm outline-none focus:border-white/40" />
            <button type="submit" className="px-5 py-2.5 bg-white text-primary rounded-xl font-semibold text-sm hover:bg-white/90 transition-all shrink-0">
              Subscribe
            </button>
          </form>
        </div>
      </section>

      {/* Download / CTA */}
      <section className="py-20 px-4 sm:px-6 lg:px-8" style={{ background: 'var(--brand-gradient)' }}>
        <div className="max-w-4xl mx-auto text-center text-white">
          <motion.div {...fadeUp}>
            <h2 className="text-3xl sm:text-4xl font-extrabold mb-4">Ready to Simplify Your Bills?</h2>
            <p className="text-lg text-white/85 mb-8 max-w-2xl mx-auto">
              Join thousands of Malawians who trust SmartPay Utilities for their everyday payments.
            </p>
            <div className="flex flex-wrap justify-center gap-4 mb-8">
              <button onClick={() => navigate('/register')} className="px-8 py-4 bg-white text-primary rounded-xl font-bold text-lg hover:bg-white/90 transition-all shadow-xl flex items-center gap-2">
                <Users className="w-5 h-5" /> Create Free Account
              </button>
              <button onClick={() => navigate('/login')} className="px-8 py-4 border-2 border-white/60 text-white rounded-xl font-bold text-lg hover:bg-white/10 transition-all flex items-center gap-2">
                <Monitor className="w-5 h-5" /> Sign In to Web App
              </button>
            </div>
            <div className="flex flex-wrap justify-center gap-6 text-sm text-white/80">
              <span className="flex items-center gap-2"><Smartphone className="w-4 h-4" /> iOS & Android apps</span>
              <span className="flex items-center gap-2"><Building2 className="w-4 h-4" /> Corporate billing</span>
              <span className="flex items-center gap-2"><Shield className="w-4 h-4" /> PayChangu secure checkout</span>
            </div>
          </motion.div>
        </div>
      </section>

      {/* Footer */}
      <footer id="about" className="eco-footer-dark py-16 px-4 sm:px-6 lg:px-8">
        <div className="max-w-7xl mx-auto">
          <div className="grid sm:grid-cols-2 lg:grid-cols-4 gap-12 mb-12">
            <div>
              <div className="flex items-center gap-3 mb-4">
                <div className="eco-sidebar-logo !w-10 !h-10">
                  <Zap className="w-5 h-5" />
                </div>
                <span className="font-bold text-xl">SmartPay Utilities</span>
              </div>
              <p className="text-white/60 text-sm mb-4 leading-relaxed">
                The easiest way to pay your utility bills in Malawi. Fast, secure, and always available.
              </p>
              <p className="text-white/60 text-sm flex items-center gap-2">
                <Phone className="w-4 h-4" /> 0994123079
              </p>
              <p className="text-white/60 text-sm mt-2">
                <a href={`mailto:${CONTACT_EMAIL}`} className="hover:text-white transition-colors">{CONTACT_EMAIL}</a>
              </p>
              <p className="text-white/60 text-sm mt-1">
                <a href={SITE_URL} className="hover:text-white transition-colors" target="_blank" rel="noopener noreferrer">
                  {SITE_URL.replace(/^https?:\/\//, '')}
                </a>
              </p>
            </div>
            <div>
              <h4 className="font-bold mb-4">Services</h4>
              <ul className="space-y-2 text-white/60 text-sm">
                <li><a href="#services" className="hover:text-white transition-colors cursor-pointer">Electricity (ESCOM)</a></li>
                <li><a href="#services" className="hover:text-white transition-colors cursor-pointer">Water Bills</a></li>
                <li><a href="#services" className="hover:text-white transition-colors cursor-pointer">DStv & GOtv</a></li>
                <li><a href="#platform" className="hover:text-white transition-colors cursor-pointer">Corporate Billing</a></li>
              </ul>
            </div>
            <div>
              <h4 className="font-bold mb-4">Platform</h4>
              <ul className="space-y-2 text-white/60 text-sm">
                <li><button type="button" onClick={() => navigate('/login')} className="hover:text-white transition-colors cursor-pointer">Web Dashboard</button></li>
                <li><button type="button" onClick={() => navigate('/register')} className="hover:text-white transition-colors cursor-pointer">Mobile App</button></li>
                <li><a href="#how-it-works" className="hover:text-white transition-colors cursor-pointer">How It Works</a></li>
                <li><a href="#faq" className="hover:text-white transition-colors cursor-pointer">FAQ</a></li>
              </ul>
            </div>
            <div>
              <h4 className="font-bold mb-4">Legal</h4>
              <ul className="space-y-2 text-white/60 text-sm">
                <li><a href="#" className="hover:text-white transition-colors cursor-pointer">Privacy Policy</a></li>
                <li><a href="#" className="hover:text-white transition-colors cursor-pointer">Terms of Service</a></li>
                <li><a href="#" className="hover:text-white transition-colors cursor-pointer">Refund Policy</a></li>
              </ul>
            </div>
          </div>
          <div className="border-t border-white/10 pt-8 flex flex-col sm:flex-row justify-between items-center gap-4">
            <p className="text-white/50 text-sm">© 2024 SmartPay Utilities. All rights reserved. Made in Malawi</p>
            <div className="flex gap-4">
              {['facebook', 'twitter', 'instagram', 'whatsapp'].map((social) => (
                <a key={social} href="#" className="w-10 h-10 bg-white/10 rounded-xl flex items-center justify-center hover:bg-primary transition-colors cursor-pointer">
                  <span className="sr-only">{social}</span>
                  {social === 'facebook' && <svg className="w-5 h-5" fill="currentColor" viewBox="0 0 24 24"><path d="M18 2h-3a5 5 0 00-5 5v3H7v4h3v8h4v-8h3l1-4h-4V7a1 1 0 011-1h3z"/></svg>}
                  {social === 'twitter' && <svg className="w-5 h-5" fill="currentColor" viewBox="0 0 24 24"><path d="M23 3a10.9 10.9 0 01-3.14 1.53 4.48 4.48 0 00-7.86 3v1A10.66 10.66 0 013 4s-4 9 5 13a11.64 11.64 0 01-7 2c9 5 20 0 20-11.5a4.5 4.5 0 00-.08-.83A7.72 7.72 0 0023 3z"/></svg>}
                  {social === 'instagram' && <svg className="w-5 h-5" fill="currentColor" viewBox="0 0 24 24"><path d="M12 2.163c3.204 0 3.584.012 4.85.07 3.252.148 4.771 1.691 4.919 4.919.058 1.265.069 1.645.069 4.849 0 3.205-.012 3.584-.069 4.849-.149 3.225-1.664 4.771-4.919 4.919-1.266.058-1.644.07-4.85.07-3.204 0-3.584-.012-4.849-.07-3.26-.149-4.771-1.699-4.919-4.92-.058-1.265-.07-1.644-.07-4.849 0-3.204.013-3.583.07-4.849.149-3.227 1.664-4.771 4.919-4.919 1.266-.057 1.645-.069 4.849-.069zM12 0C8.741 0 8.333.014 7.053.072 2.695.272.273 2.69.073 7.052.014 8.333 0 8.741 0 12c0 3.259.014 3.668.072 4.948.2 4.358 2.618 6.78 6.98 6.98C8.333 23.986 8.741 24 12 24c3.259 0 3.668-.014 4.948-.072 4.354-.2 6.782-2.618 6.979-6.98.059-1.28.073-1.689.073-4.948 0-3.259-.014-3.667-.072-4.947-.196-4.354-2.617-6.78-6.979-6.98C15.668.014 15.259 0 12 0zm0 5.838a6.162 6.162 0 100 12.324 6.162 6.162 0 000-12.324zM12 16a4 4 0 110-8 4 4 0 010 8zm6.406-11.845a1.44 1.44 0 100 2.881 1.44 1.44 0 000-2.881z"/></svg>}
                  {social === 'whatsapp' && <svg className="w-5 h-5" fill="currentColor" viewBox="0 0 24 24"><path d="M17.472 14.382c-.297-.149-1.758-.867-2.03-.967-.273-.099-.471-.148-.67.15-.197.297-.767.966-.94 1.164-.173.199-.347.223-.644.075-.297-.15-1.255-.463-2.39-1.475-.883-.788-1.48-1.761-1.653-2.059-.173-.297-.018-.458.13-.606.134-.133.298-.347.446-.52.149-.174.198-.298.298-.497.099-.198.05-.371-.025-.52-.075-.149-.669-1.612-.916-2.207-.242-.579-.487-.5-.669-.51-.173-.008-.371-.01-.57-.01-.198 0-.52.074-.792.372-.272.297-1.04 1.016-1.04 2.479 0 1.462 1.065 2.875 1.213 3.074.149.198 2.096 3.2 5.077 4.487.709.306 1.262.489 1.694.625.712.227 1.36.195 1.871.118.571-.085 1.758-.719 2.006-1.413.248-.694.248-1.289.173-1.413-.074-.124-.272-.198-.57-.347m-5.421 7.403h-.004a9.87 9.87 0 01-5.031-1.378l-.361-.214-3.741.982.998-3.648-.235-.374a9.86 9.86 0 01-1.51-5.26c.001-5.45 4.436-9.884 9.888-9.884 2.64 0 5.122 1.03 6.988 2.898a9.825 9.825 0 012.893 6.994c-.003 5.45-4.437 9.884-9.885 9.884m8.413-18.297A11.815 11.815 0 0012.05 0C5.495 0 .16 5.335.157 11.892c0 2.096.547 4.142 1.588 5.945L.057 24l6.305-1.654a11.882 11.882 0 005.683 1.448h.005c6.554 0 11.89-5.335 11.893-11.893a11.821 11.821 0 00-3.48-8.413z"/></svg>}
                </a>
              ))}
            </div>
          </div>
        </div>
      </footer>
    </div>
  );
};

export default LandingPage;
