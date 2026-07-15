import React from 'react';
import { CONTACT_EMAIL, SITE_URL, SUPPORT_WHATSAPP_URL, SUPPORT_WHATSAPP_NUMBER } from '../config';
import { useNavigate } from 'react-router-dom';
import { useAuth } from '../contexts/AuthContext';
import { motion } from 'framer-motion';
import { Zap, Droplets, Tv, Receipt, Shield, Clock, Smartphone, Bell, FileText, ChevronRight, Play, Users, TrendingUp, Check } from 'lucide-react';

const LandingPage = () => {
  const navigate = useNavigate();
  const { user } = useAuth();

  const welcomeName = user?.full_name?.trim()
    ? user.full_name.trim().split(/\s+/)[0]
    : 'User';

  const services = [
    {
      icon: Zap,
      title: "Electricity",
      description: "Buy prepaid electricity tokens instantly. Get your meter units delivered to your phone in seconds.",
      providers: ["ESCOM"],
      color: "bg-yellow-100 text-yellow-600"
    },
    {
      icon: Droplets,
      title: "Water",
      description: "Pay your water bills easily. Support for all major water boards across Malawi.",
      providers: ["LWB", "BWB", "NRWB"],
      color: "bg-cyan-100 text-cyan-600"
    },
    {
      icon: Tv,
      title: "TV Subscriptions",
      description: "Renew your DStv or GOtv subscription anytime. Never miss your favorite shows.",
      providers: ["DStv", "GOtv"],
      color: "bg-blue-100 text-blue-600"
    },
    {
      icon: Receipt,
      title: "More Services",
      description: "Coming soon: MRA tax payments, insurance premiums, and more utility services.",
      providers: ["MRA", "Coming Soon"],
      color: "bg-purple-100 text-purple-600"
    }
  ];

  const features = [
    { icon: Zap, title: "Instant Delivery", description: "Get your tokens and confirmations delivered instantly to your phone." },
    { icon: Shield, title: "Secure Payments", description: "Bank-level encryption protects all your transactions and personal data." },
    { icon: Clock, title: "24/7 Available", description: "Pay your bills anytime, anywhere. No queues, no waiting." },
    { icon: Smartphone, title: "Save Meters", description: "Save your meter numbers for quick payments. One tap and done." },
    { icon: Bell, title: "Smart Reminders", description: "Get notified before your subscriptions expire. Never get disconnected." },
    { icon: FileText, title: "PDF Receipts", description: "Download official receipts for all your payments. Keep your records organized." }
  ];

  const stats = [
    { value: "50K+", label: "Active Users" },
    { value: "MWK 2B+", label: "Transactions" },
    { value: "99.9%", label: "Uptime" }
  ];

  return (
    <div className="min-h-screen bg-background">
      {/* Navigation */}
      <nav className="fixed top-0 left-0 right-0 bg-background/95 backdrop-blur-md border-b border-border z-50">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 lg:px-8">
          <div className="flex justify-between items-center h-16">
            <div className="flex items-center gap-3">
              <div className="w-10 h-10 bg-gradient-to-br from-primary to-purple-400 rounded-xl flex items-center justify-center">
                <Zap className="w-5 h-5 text-white" />
              </div>
              <span className="font-bold text-xl">SmartPay Utilities</span>
            </div>
            <div className="hidden md:flex items-center gap-8">
              <a href="#services" className="text-muted-foreground hover:text-foreground transition-colors">Services</a>
              <a href="#features" className="text-muted-foreground hover:text-foreground transition-colors">Features</a>
              <a href="/about" className="text-muted-foreground hover:text-foreground transition-colors">About</a>
              <button 
                onClick={() => navigate('/login')}
                className="px-4 py-2 border-2 border-primary text-primary rounded-xl font-semibold hover:bg-primary hover:text-white transition-all"
              >
                Login
              </button>
              <button 
                onClick={() => navigate('/register')}
                className="px-4 py-2 bg-primary text-white rounded-xl font-semibold hover:bg-primary/90 transition-all"
              >
                Get Started
              </button>
            </div>
            {/* Mobile menu button */}
            <div className="md:hidden flex gap-2">
              <button 
                onClick={() => navigate('/login')}
                className="px-3 py-1.5 text-sm border border-primary text-primary rounded-lg font-medium"
              >
                Login
              </button>
              <button 
                onClick={() => navigate('/register')}
                className="px-3 py-1.5 text-sm bg-primary text-white rounded-lg font-medium"
              >
                Sign Up
              </button>
            </div>
          </div>
        </div>
      </nav>

      {/* Hero Section */}
      <section className="pt-24 pb-16 px-4 sm:px-6 lg:px-8 bg-gradient-to-b from-purple-50 to-background dark:from-purple-950/20 dark:to-background">
        <div className="max-w-7xl mx-auto">
          <div className="grid lg:grid-cols-2 gap-12 items-center">
            <motion.div 
              initial={{ opacity: 0, y: 20 }}
              animate={{ opacity: 1, y: 0 }}
              transition={{ duration: 0.6 }}
            >
              <h1 className="text-4xl sm:text-5xl lg:text-6xl font-extrabold leading-tight mb-6">
                <span className="bg-gradient-to-r from-foreground to-primary bg-clip-text text-transparent">
                  Pay Your Utility Bills in Seconds
                </span>
              </h1>
              <p className="text-lg sm:text-xl text-muted-foreground mb-8 max-w-lg">
                Buy electricity tokens, pay water bills, renew TV subscriptions - all from one app. Fast, secure, and convenient.
              </p>
              <div className="flex flex-wrap gap-4 mb-10">
                <button 
                  onClick={() => navigate('/register')}
                  className="px-6 py-3 bg-primary text-white rounded-xl font-semibold hover:bg-primary/90 transition-all flex items-center gap-2 shadow-lg shadow-primary/30"
                >
                  <Zap className="w-5 h-5" /> Get Started Free
                </button>
                <a 
                  href="#services"
                  className="px-6 py-3 border-2 border-border text-foreground rounded-xl font-semibold hover:border-primary hover:text-primary transition-all flex items-center gap-2"
                >
                  <Play className="w-5 h-5" /> Learn More
                </a>
              </div>
              <div className="flex gap-8 sm:gap-12">
                {stats.map((stat, index) => (
                  <div key={index}>
                    <div className="text-2xl sm:text-3xl font-extrabold text-primary">{stat.value}</div>
                    <div className="text-sm text-muted-foreground">{stat.label}</div>
                  </div>
                ))}
              </div>
            </motion.div>

            {/* Phone Mockup */}
            <motion.div 
              initial={{ opacity: 0, scale: 0.95 }}
              animate={{ opacity: 1, scale: 1 }}
              transition={{ duration: 0.6, delay: 0.2 }}
              className="relative flex justify-center lg:justify-end"
            >
              <div className="relative">
                <div className="w-72 sm:w-80 bg-gray-900 rounded-[3rem] p-3 shadow-2xl">
                  <div className="welcome-card-gradient rounded-[2.5rem] p-6 min-h-[500px]">
                    {/* Phone Header */}
                    <div className="text-center text-white mb-6">
                      <p className="text-sm opacity-80">Welcome, {welcomeName}</p>
                      <p className="text-3xl font-bold mt-1">MWK 125,000</p>
                    </div>
                    
                    {/* Quick Actions */}
                    <div className="grid grid-cols-3 gap-3 mb-6">
                      {[
                        { icon: Zap, label: "Electricity" },
                        { icon: Droplets, label: "Water" },
                        { icon: Tv, label: "TV" }
                      ].map((action, i) => (
                        <div key={i} className="bg-white/20 backdrop-blur rounded-2xl p-3 text-center text-white">
                          <action.icon className="w-6 h-6 mx-auto mb-1" />
                          <span className="text-xs">{action.label}</span>
                        </div>
                      ))}
                    </div>

                    {/* Recent Transactions */}
                    <div className="bg-white/10 backdrop-blur rounded-2xl p-4">
                      <p className="text-white/70 text-sm mb-3">Recent Transactions</p>
                      {[
                        { icon: Zap, name: "ESCOM", time: "Today, 10:30 AM", amount: "-MWK 15,000" },
                        { icon: Droplets, name: "LWB", time: "Yesterday", amount: "-MWK 8,500" },
                        { icon: Tv, name: "DStv", time: "Mar 28", amount: "-MWK 45,000" }
                      ].map((tx, i) => (
                        <div key={i} className="flex items-center justify-between py-2 border-b border-white/10 last:border-0">
                          <div className="flex items-center gap-3">
                            <div className="w-9 h-9 bg-white/20 rounded-xl flex items-center justify-center">
                              <tx.icon className="w-4 h-4 text-white" />
                            </div>
                            <div className="text-white">
                              <p className="text-sm font-medium">{tx.name}</p>
                              <p className="text-xs opacity-70">{tx.time}</p>
                            </div>
                          </div>
                          <span className="text-white font-semibold text-sm">{tx.amount}</span>
                        </div>
                      ))}
                    </div>
                  </div>
                </div>
                {/* Floating elements */}
                <div className="absolute -top-4 -right-4 w-20 h-20 bg-yellow-400 rounded-2xl flex items-center justify-center shadow-lg animate-bounce">
                  <Zap className="w-10 h-10 text-yellow-900" />
                </div>
              </div>
            </motion.div>
          </div>
        </div>
      </section>

      {/* Services Section */}
      <section id="services" className="py-20 px-4 sm:px-6 lg:px-8">
        <div className="max-w-7xl mx-auto">
          <div className="text-center mb-16">
            <h2 className="text-3xl sm:text-4xl font-extrabold mb-4">All Your Utilities, One Platform</h2>
            <p className="text-lg text-muted-foreground max-w-2xl mx-auto">
              Pay for electricity, water, TV subscriptions and more with just a few taps.
            </p>
          </div>
          <div className="grid sm:grid-cols-2 lg:grid-cols-4 gap-6">
            {services.map((service, index) => (
              <motion.div
                key={index}
                initial={{ opacity: 0, y: 20 }}
                whileInView={{ opacity: 1, y: 0 }}
                transition={{ delay: index * 0.1 }}
                viewport={{ once: true }}
                className="bg-card border border-border rounded-2xl p-6 hover:shadow-xl hover:border-primary/50 transition-all cursor-pointer group"
              >
                <div className={`w-14 h-14 ${service.color} rounded-2xl flex items-center justify-center mb-4 group-hover:scale-110 transition-transform`}>
                  <service.icon className="w-7 h-7" />
                </div>
                <h3 className="text-xl font-bold mb-2">{service.title}</h3>
                <p className="text-muted-foreground text-sm mb-4">{service.description}</p>
                <div className="flex flex-wrap gap-2">
                  {service.providers.map((provider, i) => (
                    <span key={i} className="px-3 py-1 bg-muted rounded-lg text-xs font-medium text-muted-foreground">
                      {provider}
                    </span>
                  ))}
                </div>
              </motion.div>
            ))}
          </div>
        </div>
      </section>

      {/* Features Section */}
      <section id="features" className="py-20 px-4 sm:px-6 lg:px-8 bg-gradient-to-b from-background to-purple-50 dark:to-purple-950/20">
        <div className="max-w-7xl mx-auto">
          <div className="text-center mb-16">
            <h2 className="text-3xl sm:text-4xl font-extrabold mb-4">Why Choose SmartPay Utilities?</h2>
            <p className="text-lg text-muted-foreground max-w-2xl mx-auto">
              Built for Malawians, designed for simplicity, powered by security.
            </p>
          </div>
          <div className="grid sm:grid-cols-2 lg:grid-cols-3 gap-8">
            {features.map((feature, index) => (
              <motion.div
                key={index}
                initial={{ opacity: 0, y: 20 }}
                whileInView={{ opacity: 1, y: 0 }}
                transition={{ delay: index * 0.1 }}
                viewport={{ once: true }}
                className="text-center p-6"
              >
                <div className="w-16 h-16 bg-gradient-to-br from-primary to-purple-400 rounded-2xl flex items-center justify-center mx-auto mb-4 shadow-lg shadow-primary/30">
                  <feature.icon className="w-8 h-8 text-white" />
                </div>
                <h3 className="text-lg font-bold mb-2">{feature.title}</h3>
                <p className="text-muted-foreground text-sm">{feature.description}</p>
              </motion.div>
            ))}
          </div>
        </div>
      </section>

      {/* CTA Section */}
      <section className="py-20 px-4 sm:px-6 lg:px-8 bg-gradient-to-r from-primary to-purple-600">
        <div className="max-w-4xl mx-auto text-center text-white">
          <h2 className="text-3xl sm:text-4xl font-extrabold mb-4">Ready to Simplify Your Bills?</h2>
          <p className="text-lg opacity-90 mb-8 max-w-2xl mx-auto">
            Join thousands of Malawians who trust SmartPay Utilities for their everyday payments.
          </p>
          <button 
            onClick={() => navigate('/register')}
            className="px-8 py-4 bg-white text-primary rounded-xl font-bold text-lg hover:bg-gray-100 transition-all shadow-xl flex items-center gap-2 mx-auto"
          >
            <Users className="w-5 h-5" /> Create Free Account
          </button>
        </div>
      </section>

      {/* Footer */}
      <footer id="about" className="bg-gray-900 text-white py-16 px-4 sm:px-6 lg:px-8">
        <div className="max-w-7xl mx-auto">
          <div className="grid sm:grid-cols-2 lg:grid-cols-4 gap-12 mb-12">
            <div>
              <div className="flex items-center gap-3 mb-4">
                <div className="w-10 h-10 bg-gradient-to-br from-primary to-purple-400 rounded-xl flex items-center justify-center">
                  <Zap className="w-5 h-5 text-white" />
                </div>
                <span className="font-bold text-xl">SmartPay Utilities</span>
              </div>
              <p className="text-gray-400 text-sm mb-4">
                The easiest way to pay your utility bills in Malawi. Fast, secure, and always available.
              </p>
              <p className="text-gray-400 text-sm">
                <span className="mr-2">📞</span>
                <a href={`tel:+${SUPPORT_WHATSAPP_NUMBER}`} className="hover:text-white transition-colors">
                  +265 994 123 079
                </a>
              </p>
              <p className="text-gray-400 text-sm mt-2">
                <a href={`mailto:${CONTACT_EMAIL}`} className="hover:text-white transition-colors">
                  {CONTACT_EMAIL}
                </a>
              </p>
              <p className="text-gray-400 text-sm mt-1">
                <a href={SITE_URL} className="hover:text-white transition-colors" target="_blank" rel="noopener noreferrer">
                  {SITE_URL.replace(/^https?:\/\//, '')}
                </a>
              </p>
            </div>
            <div>
              <h4 className="font-bold mb-4">Services</h4>
              <ul className="space-y-2 text-gray-400 text-sm">
                <li><a href="#" className="hover:text-white transition-colors">Electricity (ESCOM)</a></li>
                <li><a href="#" className="hover:text-white transition-colors">Water Bills</a></li>
                <li><a href="#" className="hover:text-white transition-colors">DStv & GOtv</a></li>
                <li><a href="#" className="hover:text-white transition-colors">More Coming Soon</a></li>
              </ul>
            </div>
            <div>
              <h4 className="font-bold mb-4">Company</h4>
              <ul className="space-y-2 text-gray-400 text-sm">
                <li><a href="/about" className="hover:text-white transition-colors">About Us</a></li>
                <li>
                  <a href="/contact" className="hover:text-white transition-colors">Contact</a>
                </li>
                <li><a href="#" className="hover:text-white transition-colors">Careers</a></li>
                <li><a href="#" className="hover:text-white transition-colors">Press</a></li>
              </ul>
            </div>
            <div>
              <h4 className="font-bold mb-4">Legal</h4>
              <ul className="space-y-2 text-gray-400 text-sm">
                <li><a href="/privacy" className="hover:text-white transition-colors">Privacy Policy</a></li>
                <li><a href="/terms" className="hover:text-white transition-colors">Terms of Service</a></li>
                <li><a href="#" className="hover:text-white transition-colors">Refund Policy</a></li>
              </ul>
            </div>
          </div>
          <div className="border-t border-gray-800 pt-8 flex flex-col sm:flex-row justify-between items-center gap-4">
            <p className="text-gray-400 text-sm">© 2024 SmartPay Utilities. All rights reserved. Made in Malawi 🇲🇼</p>
            <div className="flex gap-4">
              {['facebook', 'twitter', 'instagram', 'whatsapp'].map((social) => (
                <a
                  key={social}
                  href={social === 'whatsapp' ? SUPPORT_WHATSAPP_URL : '#'}
                  target={social === 'whatsapp' ? '_blank' : undefined}
                  rel={social === 'whatsapp' ? 'noopener noreferrer' : undefined}
                  className="w-10 h-10 bg-gray-800 rounded-xl flex items-center justify-center hover:bg-primary transition-colors"
                >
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