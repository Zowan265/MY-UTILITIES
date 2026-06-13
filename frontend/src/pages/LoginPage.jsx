/**
 * Login Page — EcoCare split-screen with purple gradient panel
 */
import React, { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { motion } from 'framer-motion';
import { User, Shield, ChevronRight, Plus, Loader2, Eye, EyeOff, Zap } from 'lucide-react';
import axios from 'axios';
import { toast } from 'sonner';
import { useAuth } from '../contexts/AuthContext';
import { API_URL, BACKEND_URL } from '../config';

const LoginPage = () => {
  const [identifier, setIdentifier] = useState("");
  const [pin, setPin] = useState("");
  const [showPin, setShowPin] = useState(false);
  const [loading, setLoading] = useState(false);
  const { login } = useAuth();
  const navigate = useNavigate();

  const handleLogin = async (e) => {
    e.preventDefault();
    if (!identifier.trim()) { toast.error("Please enter your email or phone number"); return; }
    if (!pin || pin.length < 4) { toast.error("Please enter your PIN (4-6 digits)"); return; }

    setLoading(true);
    try {
      const response = await axios.post(`${API_URL}/auth/login`, { identifier, pin });
      login(response.data.access_token, response.data.user);
      toast.success("Welcome back!");
      navigate(response.data.user.is_admin ? "/admin" : "/");
    } catch (error) {
      if (!error.response) {
        toast.error(`Cannot reach API at ${BACKEND_URL}. Start the backend (port 8001) and MongoDB, then try again.`);
      } else {
        const detail = error.response?.data?.detail;
        toast.error(typeof detail === "string" ? detail : detail?.[0]?.msg || "Login failed");
      }
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="min-h-screen flex">
      {/* Left gradient panel */}
      <div className="hidden lg:flex lg:w-1/2 relative overflow-hidden items-center justify-center p-12" style={{ background: 'var(--brand-gradient)' }}>
        <div className="absolute top-12 left-12 flex items-center gap-3 text-white">
          <div className="eco-sidebar-logo"><Zap className="w-5 h-5" /></div>
          <span className="font-bold text-lg">SmartPay Utilities</span>
        </div>
        <div className="relative z-10 max-w-md text-white">
          <h1 className="text-4xl font-extrabold mb-4 leading-tight">Welcome Back,<br />Utility Pro</h1>
          <p className="text-white/75 text-lg leading-relaxed">
            Continue managing your bills, tokens, and subscriptions. Your payments await.
          </p>
          <div className="flex gap-4 mt-10">
            <div className="eco-glass-stat flex-1">
              <p className="text-2xl font-extrabold">50K+</p>
              <p className="text-xs text-white/65 mt-1">Active Members</p>
            </div>
            <div className="eco-glass-stat flex-1">
              <p className="text-2xl font-extrabold">2M+</p>
              <p className="text-xs text-white/65 mt-1">Bills Paid</p>
            </div>
          </div>
        </div>
        <div className="absolute w-32 h-32 rounded-2xl bg-white/5 top-1/4 right-12 rotate-12" aria-hidden />
        <div className="absolute w-20 h-20 rounded-xl bg-white/5 bottom-1/4 left-16 -rotate-6" aria-hidden />
      </div>

      {/* Right form panel */}
      <div className="flex-1 flex items-center justify-center eco-page p-6 sm:p-10">
        <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="w-full max-w-md">
          <div className="lg:hidden flex items-center gap-3 mb-8">
            <div className="eco-sidebar-logo !w-10 !h-10"><Zap className="w-5 h-5" /></div>
            <span className="font-bold text-lg">SmartPay Utilities</span>
          </div>

          <h2 className="text-2xl font-extrabold mb-1">Sign in to your account</h2>
          <p className="text-[var(--eco-muted)] text-sm mb-8">
            Don&apos;t have an account?{' '}
            <button type="button" onClick={() => navigate('/register')} className="text-primary font-semibold hover:underline">
              Sign up
            </button>
          </p>

          <div className="eco-card eco-card-padded !p-8" data-testid="login-card">
            <form onSubmit={handleLogin} className="space-y-5">
              <div>
                <label className="block text-sm font-medium mb-1.5">Email or Phone</label>
                <div className="relative">
                  <User className="absolute left-3.5 top-1/2 -translate-y-1/2 w-4 h-4 text-[var(--eco-muted)]" />
                  <input
                    type="text"
                    value={identifier}
                    onChange={(e) => setIdentifier(e.target.value)}
                    placeholder="name@example.com or 0991234567"
                    className="eco-input !pl-10"
                    data-testid="identifier-input"
                  />
                </div>
              </div>

              <div>
                <div className="flex justify-between items-center mb-1.5">
                  <label className="block text-sm font-medium">PIN</label>
                  <button type="button" onClick={() => navigate('/forgot-pin')} className="text-xs text-primary font-medium hover:underline" data-testid="forgot-pin-link">
                    Forgot PIN?
                  </button>
                </div>
                <div className="relative">
                  <Shield className="absolute left-3.5 top-1/2 -translate-y-1/2 w-4 h-4 text-[var(--eco-muted)]" />
                  <input
                    type={showPin ? 'text' : 'password'}
                    inputMode="numeric"
                    maxLength={6}
                    value={pin}
                    onChange={(e) => setPin(e.target.value.replace(/\D/g, ''))}
                    placeholder="Enter your PIN"
                    className="eco-input !pl-10 !pr-10 tracking-widest"
                    data-testid="pin-input"
                  />
                  <button
                    type="button"
                    onClick={() => setShowPin((prev) => !prev)}
                    className="absolute right-3.5 top-1/2 -translate-y-1/2 text-[var(--eco-muted)] hover:text-foreground"
                    aria-label={showPin ? 'Hide PIN' : 'Show PIN'}
                    data-testid="toggle-pin-visibility"
                  >
                    {showPin ? <EyeOff className="w-4 h-4" /> : <Eye className="w-4 h-4" />}
                  </button>
                </div>
              </div>

              <button type="submit" disabled={loading} className="eco-btn-primary w-full !py-3.5" data-testid="login-btn">
                {loading ? <Loader2 className="w-5 h-5 animate-spin" /> : <>Sign In <ChevronRight className="w-5 h-5" /></>}
              </button>
            </form>

            <div className="flex items-center gap-4 my-6">
              <div className="flex-1 h-px bg-[var(--eco-border)]" />
              <span className="text-sm text-[var(--eco-muted)]">or</span>
              <div className="flex-1 h-px bg-[var(--eco-border)]" />
            </div>

            <button onClick={() => navigate('/register')} className="eco-btn-outline w-full !py-3.5" data-testid="create-account-btn">
              <Plus className="w-5 h-5" /> Create Account
            </button>
          </div>

          <p className="text-center text-xs text-[var(--eco-muted)] mt-6">
            By signing in, you agree to our Terms of Service and Privacy Policy
          </p>
        </motion.div>
      </div>
    </div>
  );
};

export default LoginPage;
