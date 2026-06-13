/**
 * Settings Page — EcoCare-inspired card groups
 */
import React, { useState, useEffect } from 'react';
import { motion } from 'framer-motion';
import { Shield, Settings, Bell, Sun, Moon, LogOut, Loader2 } from 'lucide-react';
import axios from 'axios';
import { toast } from 'sonner';
import { useAuth } from '../contexts/AuthContext';
import { useTheme } from '../contexts/ThemeContext';
import { API_URL } from '../config';

const ProfilePage = () => {
  const { user, updateUser, logout } = useAuth();
  const { theme, toggleTheme } = useTheme();
  const [formData, setFormData] = useState({ full_name: user?.full_name || "", email: user?.email || "" });
  const [loading, setLoading] = useState(false);
  const [showChangePIN, setShowChangePIN] = useState(false);
  const [pinData, setPinData] = useState({ newPin: "", confirmPin: "" });
  const [pinLoading, setPinLoading] = useState(false);
  const [settings, setSettings] = useState({
    language: localStorage.getItem("app_language") || "en",
    emailNotifications: true,
    biometricEnabled: localStorage.getItem("biometric_enabled") === "true"
  });
  const [biometricSupported, setBiometricSupported] = useState(false);

  useEffect(() => {
    if (window.PublicKeyCredential) {
      PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable()
        .then(available => setBiometricSupported(available))
        .catch(() => setBiometricSupported(false));
    }
    loadNotificationSettings();
  }, []);

  const loadNotificationSettings = async () => {
    try {
      const token = localStorage.getItem("auth_token");
      const response = await axios.get(`${API_URL}/notifications/settings`, {
        headers: { Authorization: `Bearer ${token}` }
      });
      setSettings(prev => ({ ...prev, emailNotifications: response.data.payment_notifications ?? true }));
    } catch (error) {
      console.error("Failed to load settings:", error);
    }
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    setLoading(true);
    try {
      const token = localStorage.getItem("auth_token");
      const params = new URLSearchParams();
      if (formData.full_name) params.append("full_name", formData.full_name);
      if (formData.email) params.append("email", formData.email);
      const response = await axios.put(`${API_URL}/auth/profile?${params.toString()}`, {}, {
        headers: { Authorization: `Bearer ${token}` }
      });
      updateUser(response.data);
      toast.success("Profile updated!");
    } catch (error) {
      toast.error(error.response?.data?.detail || "Failed to update profile");
    } finally {
      setLoading(false);
    }
  };

  const handleChangePIN = async (e) => {
    e.preventDefault();
    if (pinData.newPin.length < 4 || pinData.newPin.length > 6) { toast.error("PIN must be 4-6 digits"); return; }
    if (pinData.newPin !== pinData.confirmPin) { toast.error("PINs do not match"); return; }
    if (!/^\d+$/.test(pinData.newPin)) { toast.error("PIN must contain only numbers"); return; }

    setPinLoading(true);
    try {
      const token = localStorage.getItem("auth_token");
      await axios.post(`${API_URL}/auth/set-pin`, { pin: pinData.newPin }, {
        headers: { Authorization: `Bearer ${token}` }
      });
      toast.success("PIN changed successfully!");
      setShowChangePIN(false);
      setPinData({ newPin: "", confirmPin: "" });
    } catch (error) {
      toast.error(error.response?.data?.detail || "Failed to change PIN");
    } finally {
      setPinLoading(false);
    }
  };

  const handleLanguageChange = (lang) => {
    setSettings(prev => ({ ...prev, language: lang }));
    localStorage.setItem("app_language", lang);
    toast.success(lang === "en" ? "Language set to English" : lang === "ny" ? "Chilankhulo chasinthidwa ku Chichewa" : "Sprache auf Deutsch gesetzt");
    window.location.reload();
  };

  const handleBiometricToggle = async () => {
    if (!biometricSupported) { toast.error("Biometric authentication not supported"); return; }

    if (!settings.biometricEnabled) {
      try {
        const challenge = new Uint8Array(32);
        crypto.getRandomValues(challenge);
        const credential = await navigator.credentials.create({
          publicKey: {
            challenge,
            rp: { name: "SmartPay Utilities", id: window.location.hostname },
            user: { id: new TextEncoder().encode(user.id), name: user.phone, displayName: user.full_name || user.phone },
            pubKeyCredParams: [{ alg: -7, type: "public-key" }, { alg: -257, type: "public-key" }],
            authenticatorSelection: { authenticatorAttachment: "platform", userVerification: "required" },
            timeout: 60000
          }
        });
        if (credential) {
          localStorage.setItem("biometric_enabled", "true");
          localStorage.setItem("biometric_credential_id", btoa(String.fromCharCode(...new Uint8Array(credential.rawId))));
          setSettings(prev => ({ ...prev, biometricEnabled: true }));
          toast.success("Biometric authentication enabled!");
        }
      } catch {
        toast.error("Failed to enable biometric authentication");
      }
    } else {
      localStorage.removeItem("biometric_enabled");
      localStorage.removeItem("biometric_credential_id");
      setSettings(prev => ({ ...prev, biometricEnabled: false }));
      toast.success("Biometric authentication disabled");
    }
  };

  const handleEmailNotificationToggle = async () => {
    try {
      const token = localStorage.getItem("auth_token");
      const newValue = !settings.emailNotifications;
      await axios.put(`${API_URL}/notifications/settings?payment_notifications=${newValue}&expiry_notifications=${newValue}`, {}, {
        headers: { Authorization: `Bearer ${token}` }
      });
      setSettings(prev => ({ ...prev, emailNotifications: newValue }));
      toast.success(newValue ? "Email notifications enabled" : "Email notifications disabled");
    } catch {
      toast.error("Failed to update notification settings");
    }
  };

  const languages = [
    { code: "en", name: "English", flag: "🇬🇧" },
    { code: "ny", name: "Chichewa", flag: "🇲🇼" },
    { code: "de", name: "Deutsch", flag: "🇩🇪" }
  ];

  const initials = (user?.full_name || 'U').trim().split(' ').filter(Boolean).map((p) => p[0]).join('').slice(0, 2).toUpperCase();

  const Toggle = ({ enabled, onClick, disabled }) => (
    <button
      type="button"
      onClick={onClick}
      disabled={disabled}
      className={`relative w-11 h-6 rounded-full transition-all ${enabled ? 'bg-primary' : 'bg-muted'} ${disabled ? 'opacity-50 cursor-not-allowed' : ''}`}
    >
      <div className={`absolute w-5 h-5 bg-white rounded-full top-0.5 transition-all shadow-sm ${enabled ? 'left-[22px]' : 'left-0.5'}`} />
    </button>
  );

  return (
    <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="max-w-2xl mx-auto space-y-6">
      <div className="eco-page-header">
        <div className="badges">
          <span className="eco-badge eco-badge-muted">Account settings</span>
          {user?.is_admin && <span className="eco-badge eco-badge-brand">Admin</span>}
        </div>
        <h1 className="eco-page-title">Settings</h1>
        <p className="eco-page-desc">Manage your profile, security, and notification preferences.</p>
      </div>

      <div className="eco-hero-panel flex items-center gap-4">
        <div className="eco-glass-stat !w-16 !h-16 !p-0 flex items-center justify-center text-xl font-extrabold shrink-0">
          {initials}
        </div>
        <div className="relative z-10">
          <p className="text-lg font-extrabold">{user?.full_name || 'User'}</p>
          <p className="text-white/75 text-sm">{user?.phone}</p>
        </div>
      </div>

      <div className="eco-settings-section">
        <p className="eco-settings-label">Profile</p>
        <div className="eco-card">
          <form onSubmit={handleSubmit} className="p-5 space-y-4">
            <div>
              <label className="block text-sm font-medium mb-1.5">Full Name</label>
              <input type="text" value={formData.full_name} onChange={(e) => setFormData(prev => ({ ...prev, full_name: e.target.value }))}
                placeholder="Enter your full name" className="eco-input" />
            </div>
            <div>
              <label className="block text-sm font-medium mb-1.5">Email</label>
              <input type="email" value={formData.email} onChange={(e) => setFormData(prev => ({ ...prev, email: e.target.value }))}
                placeholder="Enter your email" className="eco-input" />
            </div>
            <button type="submit" disabled={loading} className="eco-btn-primary w-full !py-3">
              {loading ? <Loader2 className="w-5 h-5 animate-spin" /> : "Save changes"}
            </button>
          </form>
        </div>
      </div>

      <div className="eco-settings-section">
        <p className="eco-settings-label">Security</p>
        <div className="eco-card overflow-hidden">
          <button type="button" className="eco-settings-tile" onClick={() => setShowChangePIN(!showChangePIN)} data-testid="change-pin-btn">
            <div className="eco-settings-icon"><Settings className="w-4 h-4" /></div>
            <div className="flex-1">
              <p className="font-semibold text-sm">Change PIN</p>
              <p className="text-xs text-[var(--eco-muted)]">Update your login PIN</p>
            </div>
            <span className="text-sm text-primary font-medium">{showChangePIN ? 'Cancel' : 'Change'}</span>
          </button>

          {showChangePIN && (
            <motion.form initial={{ opacity: 0 }} animate={{ opacity: 1 }} onSubmit={handleChangePIN} className="p-5 border-t border-[var(--eco-border)] space-y-3 bg-[var(--eco-surface)]">
              <input type="password" inputMode="numeric" maxLength={6} value={pinData.newPin} onChange={(e) => setPinData(prev => ({ ...prev, newPin: e.target.value.replace(/\D/g, "") }))}
                placeholder="New PIN (4-6 digits)" className="eco-input text-center tracking-widest" data-testid="new-pin-input" />
              <input type="password" inputMode="numeric" maxLength={6} value={pinData.confirmPin} onChange={(e) => setPinData(prev => ({ ...prev, confirmPin: e.target.value.replace(/\D/g, "") }))}
                placeholder="Confirm new PIN" className="eco-input text-center tracking-widest" data-testid="confirm-pin-input" />
              <button type="submit" disabled={pinLoading} className="eco-btn-primary w-full" data-testid="save-pin-btn">
                {pinLoading ? <Loader2 className="w-4 h-4 animate-spin" /> : "Save new PIN"}
              </button>
            </motion.form>
          )}

          <div className="eco-settings-tile">
            <div className="eco-settings-icon"><Shield className="w-4 h-4" /></div>
            <div className="flex-1">
              <p className="font-semibold text-sm">Biometric login</p>
              <p className="text-xs text-[var(--eco-muted)]">{biometricSupported ? 'Fingerprint or face ID' : 'Not supported on this device'}</p>
            </div>
            <Toggle enabled={settings.biometricEnabled} onClick={handleBiometricToggle} disabled={!biometricSupported} />
          </div>
        </div>
      </div>

      <div className="eco-settings-section">
        <p className="eco-settings-label">Preferences</p>
        <div className="eco-card overflow-hidden">
          <div className="eco-settings-tile">
            <div className="eco-settings-icon"><Bell className="w-4 h-4" /></div>
            <div className="flex-1">
              <p className="font-semibold text-sm">Email notifications</p>
              <p className="text-xs text-[var(--eco-muted)]">Payment & subscription alerts</p>
            </div>
            <Toggle enabled={settings.emailNotifications} onClick={handleEmailNotificationToggle} data-testid="email-notif-toggle" />
          </div>
          <div className="eco-settings-tile">
            <div className="eco-settings-icon">
              {theme === 'dark' ? <Moon className="w-4 h-4" /> : <Sun className="w-4 h-4" />}
            </div>
            <div className="flex-1">
              <p className="font-semibold text-sm">Dark mode</p>
              <p className="text-xs text-[var(--eco-muted)]">{theme === 'dark' ? 'Dark theme active' : 'Light theme active'}</p>
            </div>
            <Toggle enabled={theme === 'dark'} onClick={toggleTheme} data-testid="theme-toggle" />
          </div>
        </div>
      </div>

      <div className="eco-settings-section">
        <p className="eco-settings-label">Language</p>
        <div className="eco-card p-4">
          <div className="grid grid-cols-3 gap-3">
            {languages.map((lang) => (
              <button key={lang.code} onClick={() => handleLanguageChange(lang.code)}
                className={`p-4 rounded-xl border-2 transition-all flex flex-col items-center gap-2 ${
                  settings.language === lang.code
                    ? "border-primary bg-primary/5"
                    : "border-[var(--eco-border)] hover:border-primary/30"
                }`} data-testid={`lang-${lang.code}`}>
                <span className="text-2xl">{lang.flag}</span>
                <span className={`text-sm font-medium ${settings.language === lang.code ? "text-primary" : ""}`}>{lang.name}</span>
              </button>
            ))}
          </div>
        </div>
      </div>

      <button onClick={logout} className="w-full py-3.5 rounded-xl font-semibold text-red-500 border border-red-200 bg-red-50 hover:bg-red-100 dark:bg-red-950/30 dark:border-red-900 dark:hover:bg-red-950/50 transition-all flex items-center justify-center gap-2" data-testid="logout-btn">
        <LogOut className="w-5 h-5" /> Sign out
      </button>
    </motion.div>
  );
};

export default ProfilePage;
