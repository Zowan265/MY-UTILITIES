import React, { useState, useEffect, createContext, useContext } from "react";
import "@/App.css";
import { BrowserRouter, Routes, Route, Navigate, useNavigate, useLocation } from "react-router-dom";
import axios from "axios";
import { motion, AnimatePresence } from "framer-motion";
import { Toaster, toast } from "sonner";
import {
  Zap, Droplets, Home, History, Wallet, User, LogOut, Share2, Copy,
  MapPin, Phone, ChevronRight, Plus, Trash2, Check, X, Loader2,
  CreditCard, RefreshCw, Menu, ArrowLeft, Tv, Monitor, Shield,
  Users, TrendingUp, BarChart3, Activity, Gauge, AlertTriangle,
  Calendar, PieChart, ArrowUpRight, ArrowDownRight, Lightbulb, Info,
  Bell, Download, Clock, FileText, BellRing, Settings, Sun, Moon,
  Sparkles, TrendingDown, Star, CheckCircle, QrCode, Gift, Target
} from "lucide-react";
import LandingPage from "./components/LandingPage";
import WalletPage from "./pages/WalletPage";
import RewardsPage from "./pages/RewardsPage";
import QRCodePage from "./pages/QRCodePage";
import InsightsPage from "./pages/InsightsPage";
import BuyTokenPage from "./pages/BuyTokenPage";
import MeterDashboardPage from "./pages/MeterDashboardPage";
import SubscriptionDashboardPage from "./pages/SubscriptionDashboardPage";
import RealTimeMonitoringPage from "./pages/RealTimeMonitoringPage";
import OrganizationDashboardPage from "./pages/OrganizationDashboardPage";
import SmartAutomationPage from "./pages/SmartAutomationPage";
import HistoryPage from "./pages/HistoryPage";

const BACKEND_URL = process.env.REACT_APP_BACKEND_URL;
const API = `${BACKEND_URL}/api`;

// Timeout constants (in seconds)
const OTP_TIMEOUT_SECONDS = 120; // 2 minutes
const PAYMENT_TIMEOUT_SECONDS = 120; // 2 minutes

// ===================== COUNTDOWN TIMER COMPONENT =====================
const CountdownTimer = ({ seconds, onExpire, label = "Time remaining", showProgress = true }) => {
  const [timeLeft, setTimeLeft] = useState(seconds);
  
  useEffect(() => {
    setTimeLeft(seconds);
  }, [seconds]);
  
  useEffect(() => {
    if (timeLeft <= 0) {
      onExpire?.();
      return;
    }
    
    const timer = setInterval(() => {
      setTimeLeft(prev => {
        if (prev <= 1) {
          clearInterval(timer);
          onExpire?.();
          return 0;
        }
        return prev - 1;
      });
    }, 1000);
    
    return () => clearInterval(timer);
  }, [timeLeft, onExpire]);
  
  const minutes = Math.floor(timeLeft / 60);
  const secs = timeLeft % 60;
  const progress = (timeLeft / seconds) * 100;
  const isWarning = timeLeft <= 30;
  const isCritical = timeLeft <= 10;
  
  return (
    <div className="flex flex-col items-center gap-2">
      <div className={`flex items-center gap-2 text-sm ${isCritical ? 'text-red-500 animate-pulse' : isWarning ? 'text-amber-500' : 'text-muted-foreground'}`}>
        <Clock className="w-4 h-4" />
        <span>{label}:</span>
        <span className="font-mono font-bold text-lg">
          {String(minutes).padStart(2, '0')}:{String(secs).padStart(2, '0')}
        </span>
      </div>
      {showProgress && (
        <div className="w-full h-2 bg-muted rounded-full overflow-hidden">
          <div 
            className={`h-full transition-all duration-1000 ease-linear ${isCritical ? 'bg-red-500' : isWarning ? 'bg-amber-500' : 'bg-primary'}`}
            style={{ width: `${progress}%` }}
          />
        </div>
      )}
    </div>
  );
};

// Translations
const translations = {
  en: {
    welcome: "Welcome back!",
    manageTokens: "Manage your utility tokens",
    totalSpent: "Total Spent",
    tokensPurchased: "Tokens Purchased",
    savedMeters: "Saved Meters",
    electricity: "Electricity",
    water: "Water",
    recentTransactions: "Recent Transactions",
    noTransactions: "No transactions yet",
    buyFirstToken: "Buy your first token",
    viewAll: "View all",
    home: "Home",
    buyToken: "Buy Token",
    meters: "Meters",
    subscriptions: "Subscriptions",
    history: "History",
    accounts: "Accounts",
    profile: "Profile",
    logout: "Logout",
    login: "Login",
    enterPhone: "Enter your phone number",
    enterPin: "Enter your PIN to login",
    forgotPin: "Forgot PIN? Use OTP to recover",
    continue: "Continue",
    verifyOtp: "Verify OTP",
    createPin: "Create Your PIN",
    setPinDesc: "Set a 4-6 digit PIN for quick login",
    createAccount: "Create Account",
    expiringSubscriptions: "Expiring Subscriptions",
    daysLeft: "days left",
    expiresToday: "Expires today!",
    renewNow: "Renew Now"
  },
  ny: {
    welcome: "Takulandirani!",
    manageTokens: "Yanganirani ma token anu",
    totalSpent: "Zonse Zogulitsa",
    tokensPurchased: "Ma Token Ogula",
    savedMeters: "Ma Meter Osungidwa",
    electricity: "Magetsi",
    water: "Madzi",
    recentTransactions: "Zochitika Zamakono",
    noTransactions: "Palibe zochitika",
    buyFirstToken: "Gulani token yoyamba",
    viewAll: "Onani zonse",
    home: "Kunyumba",
    buyToken: "Gula Token",
    meters: "Ma Meter",
    subscriptions: "Malipiro",
    history: "Mbiri",
    accounts: "Maakaunti",
    profile: "Mbiri Yanu",
    logout: "Tulukani",
    login: "Lowani",
    enterPhone: "Lembani nambala ya foni yanu",
    enterPin: "Lembani PIN yanu kuti mulowe",
    forgotPin: "Mwaiwaira PIN? Gwiritsani ntchito OTP",
    continue: "Pitirizani",
    verifyOtp: "Tsimikizirani OTP",
    createPin: "Pangani PIN Yanu",
    setPinDesc: "Ikani PIN ya manambala 4-6 kuti mulowe msanga",
    createAccount: "Pangani Akaunti",
    expiringSubscriptions: "Malipiro Amatha Posachedwa",
    daysLeft: "masiku otsala",
    expiresToday: "Amatha lero!",
    renewNow: "Bwerezetsani Tsopano"
  },
  de: {
    welcome: "Willkommen zurück!",
    manageTokens: "Verwalten Sie Ihre Versorgungstoken",
    totalSpent: "Gesamt ausgegeben",
    tokensPurchased: "Gekaufte Token",
    savedMeters: "Gespeicherte Zähler",
    electricity: "Strom",
    water: "Wasser",
    recentTransactions: "Letzte Transaktionen",
    noTransactions: "Noch keine Transaktionen",
    buyFirstToken: "Kaufen Sie Ihr erstes Token",
    viewAll: "Alle anzeigen",
    home: "Startseite",
    buyToken: "Token kaufen",
    meters: "Zähler",
    subscriptions: "Abonnements",
    history: "Verlauf",
    accounts: "Konten",
    profile: "Profil",
    logout: "Abmelden",
    login: "Anmelden",
    enterPhone: "Geben Sie Ihre Telefonnummer ein",
    enterPin: "Geben Sie Ihre PIN ein",
    forgotPin: "PIN vergessen? OTP verwenden",
    continue: "Weiter",
    verifyOtp: "OTP bestätigen",
    createPin: "PIN erstellen",
    setPinDesc: "Legen Sie eine 4-6-stellige PIN fest",
    createAccount: "Konto erstellen",
    expiringSubscriptions: "Ablaufende Abonnements",
    daysLeft: "Tage übrig",
    expiresToday: "Läuft heute ab!",
    renewNow: "Jetzt erneuern"
  }
};

// Language Context
const LanguageContext = createContext(null);
export const useLanguage = () => useContext(LanguageContext);

const LanguageProvider = ({ children }) => {
  const [language, setLanguage] = useState(localStorage.getItem("app_language") || "en");
  
  const t = (key) => translations[language]?.[key] || translations.en[key] || key;
  
  const changeLanguage = (lang) => {
    setLanguage(lang);
    localStorage.setItem("app_language", lang);
  };

  return (
    <LanguageContext.Provider value={{ language, setLanguage: changeLanguage, t }}>
      {children}
    </LanguageContext.Provider>
  );
};

// Theme Context
const ThemeContext = createContext(null);
export const useTheme = () => useContext(ThemeContext);

const ThemeProvider = ({ children }) => {
  const [theme, setTheme] = useState(() => {
    const saved = localStorage.getItem("app_theme");
    return saved || "light";
  });

  useEffect(() => {
    const root = document.documentElement;
    if (theme === "dark") {
      root.classList.add("dark");
    } else {
      root.classList.remove("dark");
    }
    localStorage.setItem("app_theme", theme);
  }, [theme]);

  const toggleTheme = () => {
    setTheme(prev => prev === "light" ? "dark" : "light");
  };

  return (
    <ThemeContext.Provider value={{ theme, setTheme, toggleTheme }}>
      {children}
    </ThemeContext.Provider>
  );
};

// Create axios instance
const api = axios.create({ baseURL: API });

api.interceptors.request.use((config) => {
  const token = localStorage.getItem("auth_token");
  if (token) {
    config.headers.Authorization = `Bearer ${token}`;
  }
  return config;
});

api.interceptors.response.use(
  (response) => response,
  (error) => {
    if (error.response?.status === 401) {
      localStorage.removeItem("auth_token");
      localStorage.removeItem("user");
      window.location.href = "/login";
    }
    return Promise.reject(error);
  }
);

// Auth Context
const AuthContext = createContext(null);
export const useAuth = () => useContext(AuthContext);

const AuthProvider = ({ children }) => {
  const [user, setUser] = useState(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    const token = localStorage.getItem("auth_token");
    const savedUser = localStorage.getItem("user");
    if (token && savedUser) {
      setUser(JSON.parse(savedUser));
    }
    setLoading(false);
  }, []);

  const login = (token, userData) => {
    localStorage.setItem("auth_token", token);
    localStorage.setItem("user", JSON.stringify(userData));
    setUser(userData);
  };

  const logout = () => {
    localStorage.removeItem("auth_token");
    localStorage.removeItem("user");
    setUser(null);
  };

  const updateUser = (userData) => {
    localStorage.setItem("user", JSON.stringify(userData));
    setUser(userData);
  };

  return (
    <AuthContext.Provider value={{ user, login, logout, updateUser, loading }}>
      {children}
    </AuthContext.Provider>
  );
};

// Protected Route
const ProtectedRoute = ({ children }) => {
  const { user, loading } = useAuth();
  if (loading) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-background">
        <Loader2 className="w-8 h-8 animate-spin text-primary" />
      </div>
    );
  }
  if (!user) return <Navigate to="/welcome" replace />;
  return children;
};

// Admin Route
const AdminRoute = ({ children }) => {
  const { user, loading } = useAuth();
  if (loading) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-background">
        <Loader2 className="w-8 h-8 animate-spin text-primary" />
      </div>
    );
  }
  if (!user) return <Navigate to="/login" replace />;
  if (!user.is_admin) return <Navigate to="/" replace />;
  return children;
};

// ===================== LOGIN PAGE =====================
const LoginPage = () => {
  const [identifier, setIdentifier] = useState("");
  const [pin, setPin] = useState("");
  const [loading, setLoading] = useState(false);
  const { login } = useAuth();
  const navigate = useNavigate();

  const handleLogin = async (e) => {
    e.preventDefault();
    
    if (!identifier.trim()) {
      toast.error("Please enter your email or phone number");
      return;
    }
    
    if (!pin || pin.length < 4) {
      toast.error("Please enter your PIN (4-6 digits)");
      return;
    }

    setLoading(true);
    try {
      const response = await axios.post(`${API}/auth/login`, { identifier, pin });
      login(response.data.access_token, response.data.user);
      toast.success("Welcome back!");
      navigate(response.data.user.is_admin ? "/admin" : "/");
    } catch (error) {
      toast.error(error.response?.data?.detail || "Login failed");
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="min-h-screen flex items-center justify-center bg-background p-4">
      <div className="absolute inset-0 gradient-primary opacity-30" />
      
      <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="w-full max-w-md relative z-10">
        {/* Logo */}
        <div className="text-center mb-8">
          <div className="w-20 h-20 bg-primary/20 rounded-2xl flex items-center justify-center mx-auto mb-4 shadow-lg">
            <Zap className="w-10 h-10 text-primary" />
          </div>
          <h1 className="text-3xl font-bold text-foreground">My Utilities</h1>
          <p className="text-muted-foreground mt-2">Pay bills, buy tokens, manage subscriptions</p>
        </div>

        {/* Login Card */}
        <div className="bg-card border border-border/50 rounded-2xl p-8 shadow-xl" data-testid="login-card">
          <h2 className="text-xl font-semibold mb-6 text-center">Welcome Back</h2>
          
          <form onSubmit={handleLogin} className="space-y-5">
            {/* Email/Phone Input */}
            <div>
              <label className="block text-sm font-medium mb-2 text-muted-foreground">Email or Phone Number</label>
              <div className="relative">
                <User className="absolute left-4 top-1/2 -translate-y-1/2 w-5 h-5 text-muted-foreground" />
                <input
                  type="text"
                  value={identifier}
                  onChange={(e) => setIdentifier(e.target.value)}
                  placeholder="email@example.com or 0991234567"
                  className="w-full pl-12 pr-4 py-4 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-2 focus:ring-primary/20 transition-all text-base"
                  data-testid="identifier-input"
                />
              </div>
            </div>

            {/* PIN Input */}
            <div>
              <label className="block text-sm font-medium mb-2 text-muted-foreground">PIN</label>
              <div className="relative">
                <Shield className="absolute left-4 top-1/2 -translate-y-1/2 w-5 h-5 text-muted-foreground" />
                <input
                  type="password"
                  inputMode="numeric"
                  maxLength={6}
                  value={pin}
                  onChange={(e) => setPin(e.target.value.replace(/\D/g, ""))}
                  placeholder="Enter your PIN"
                  className="w-full pl-12 pr-4 py-4 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-2 focus:ring-primary/20 transition-all text-base tracking-widest"
                  data-testid="pin-input"
                />
              </div>
            </div>

            {/* Forgot PIN Link */}
            <div className="text-right">
              <button type="button" onClick={() => navigate("/forgot-pin")} className="text-sm text-primary hover:underline" data-testid="forgot-pin-link">
                Forgot PIN?
              </button>
            </div>

            {/* Login Button */}
            <button type="submit" disabled={loading} className="w-full py-4 bg-primary text-white rounded-xl font-semibold hover:bg-primary/90 transition-all disabled:opacity-50 flex items-center justify-center gap-2 shadow-lg" data-testid="login-btn">
              {loading ? <Loader2 className="w-5 h-5 animate-spin" /> : <>Login <ChevronRight className="w-5 h-5" /></>}
            </button>
          </form>

          {/* Divider */}
          <div className="flex items-center gap-4 my-6">
            <div className="flex-1 h-px bg-border" />
            <span className="text-sm text-muted-foreground">or</span>
            <div className="flex-1 h-px bg-border" />
          </div>

          {/* Create Account Button */}
          <button onClick={() => navigate("/register")} className="w-full py-4 bg-secondary text-foreground border border-border rounded-xl font-semibold hover:bg-secondary/80 transition-all flex items-center justify-center gap-2" data-testid="create-account-btn">
            <Plus className="w-5 h-5" /> Create Account
          </button>
        </div>

        {/* Footer */}
        <p className="text-center text-sm text-muted-foreground mt-6">
          Secure payments powered by PayChangu
        </p>
      </motion.div>
    </div>
  );
};

// ===================== REGISTER PAGE =====================
const RegisterPage = () => {
  const [step, setStep] = useState(1); // 1: form, 2: verify
  const [formData, setFormData] = useState({ identifier: "", fullName: "", pin: "", confirmPin: "" });
  const [otp, setOtp] = useState(["", "", "", "", "", ""]);
  const [loading, setLoading] = useState(false);
  const [devOtp, setDevOtp] = useState(null);
  const [otpExpired, setOtpExpired] = useState(false);
  const [resending, setResending] = useState(false);
  const { login } = useAuth();
  const navigate = useNavigate();

  const isEmail = formData.identifier.includes("@");

  const handleRegister = async (e) => {
    e.preventDefault();
    
    if (!formData.identifier.trim()) {
      toast.error("Please enter your email or phone number");
      return;
    }
    
    if (!formData.fullName.trim() || formData.fullName.length < 2) {
      toast.error("Please enter your full name");
      return;
    }
    
    if (!formData.pin || formData.pin.length < 4 || formData.pin.length > 6) {
      toast.error("PIN must be 4-6 digits");
      return;
    }
    
    if (formData.pin !== formData.confirmPin) {
      toast.error("PINs do not match");
      return;
    }

    setLoading(true);
    try {
      const requestData = {
        full_name: formData.fullName,
        pin: formData.pin
      };
      
      if (isEmail) {
        requestData.email = formData.identifier;
      } else {
        requestData.phone = formData.identifier;
      }
      
      const response = await axios.post(`${API}/auth/register`, requestData);
      toast.success("Verification code sent!");
      if (response.data.dev_otp) setDevOtp(response.data.dev_otp);
      setOtpExpired(false);
      setStep(2);
    } catch (error) {
      toast.error(error.response?.data?.detail || "Registration failed");
    } finally {
      setLoading(false);
    }
  };

  const handleResendOtp = async () => {
    setResending(true);
    try {
      const response = await axios.post(`${API}/auth/resend-otp?identifier=${encodeURIComponent(formData.identifier)}`);
      toast.success("New verification code sent!");
      if (response.data.dev_otp) setDevOtp(response.data.dev_otp);
      setOtpExpired(false);
      setOtp(["", "", "", "", "", ""]);
    } catch (error) {
      toast.error(error.response?.data?.detail || "Failed to resend code");
    } finally {
      setResending(false);
    }
  };

  const handleOtpExpire = () => {
    setOtpExpired(true);
    toast.error("Verification code expired! Please request a new one.");
  };

  const handleOtpChange = (index, value) => {
    if (value.length > 1) return;
    const newOtp = [...otp];
    newOtp[index] = value;
    setOtp(newOtp);
    if (value && index < 5) {
      document.getElementById(`otp-${index + 1}`)?.focus();
    }
  };

  const handleOtpKeyDown = (index, e) => {
    if (e.key === "Backspace" && !otp[index] && index > 0) {
      document.getElementById(`otp-${index - 1}`)?.focus();
    }
  };

  const handleVerify = async (e) => {
    e.preventDefault();
    const code = otp.join("");
    if (code.length !== 6) {
      toast.error("Please enter the complete verification code");
      return;
    }

    setLoading(true);
    try {
      const response = await axios.post(`${API}/auth/verify-registration`, { 
        identifier: formData.identifier, 
        code 
      });
      login(response.data.access_token, response.data.user);
      toast.success("Account created successfully!");
      navigate("/");
    } catch (error) {
      toast.error(error.response?.data?.detail || "Verification failed");
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="min-h-screen flex items-center justify-center bg-background p-4">
      <div className="absolute inset-0 gradient-primary opacity-30" />
      
      <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="w-full max-w-md relative z-10">
        {/* Logo */}
        <div className="text-center mb-8">
          <div className="w-20 h-20 bg-primary/20 rounded-2xl flex items-center justify-center mx-auto mb-4 shadow-lg">
            <Zap className="w-10 h-10 text-primary" />
          </div>
          <h1 className="text-3xl font-bold text-foreground">Create Account</h1>
          <p className="text-muted-foreground mt-2">Join My Utilities today</p>
        </div>

        <div className="bg-card border border-border/50 rounded-2xl p-8 shadow-xl" data-testid="register-card">
          {step === 1 ? (
            <form onSubmit={handleRegister} className="space-y-5">
              {/* Full Name */}
              <div>
                <label className="block text-sm font-medium mb-2 text-muted-foreground">Full Name</label>
                <div className="relative">
                  <User className="absolute left-4 top-1/2 -translate-y-1/2 w-5 h-5 text-muted-foreground" />
                  <input type="text" value={formData.fullName} onChange={(e) => setFormData(p => ({ ...p, fullName: e.target.value }))}
                    placeholder="John Doe" className="w-full pl-12 pr-4 py-4 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-2 focus:ring-primary/20 transition-all"
                    data-testid="fullname-input" />
                </div>
              </div>

              {/* Email/Phone */}
              <div>
                <label className="block text-sm font-medium mb-2 text-muted-foreground">Email or Phone Number</label>
                <div className="relative">
                  {isEmail ? <CreditCard className="absolute left-4 top-1/2 -translate-y-1/2 w-5 h-5 text-muted-foreground" /> : <Phone className="absolute left-4 top-1/2 -translate-y-1/2 w-5 h-5 text-muted-foreground" />}
                  <input type="text" value={formData.identifier} onChange={(e) => setFormData(p => ({ ...p, identifier: e.target.value }))}
                    placeholder="email@example.com or 0991234567" className="w-full pl-12 pr-4 py-4 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-2 focus:ring-primary/20 transition-all"
                    data-testid="register-identifier-input" />
                </div>
              </div>

              {/* PIN */}
              <div>
                <label className="block text-sm font-medium mb-2 text-muted-foreground">Create PIN (4-6 digits)</label>
                <div className="relative">
                  <Shield className="absolute left-4 top-1/2 -translate-y-1/2 w-5 h-5 text-muted-foreground" />
                  <input type="password" inputMode="numeric" maxLength={6} value={formData.pin} onChange={(e) => setFormData(p => ({ ...p, pin: e.target.value.replace(/\D/g, "") }))}
                    placeholder="Create PIN" className="w-full pl-12 pr-4 py-4 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-2 focus:ring-primary/20 transition-all tracking-widest"
                    data-testid="register-pin-input" />
                </div>
              </div>

              {/* Confirm PIN */}
              <div>
                <label className="block text-sm font-medium mb-2 text-muted-foreground">Confirm PIN</label>
                <div className="relative">
                  <Shield className="absolute left-4 top-1/2 -translate-y-1/2 w-5 h-5 text-muted-foreground" />
                  <input type="password" inputMode="numeric" maxLength={6} value={formData.confirmPin} onChange={(e) => setFormData(p => ({ ...p, confirmPin: e.target.value.replace(/\D/g, "") }))}
                    placeholder="Confirm PIN" className="w-full pl-12 pr-4 py-4 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-2 focus:ring-primary/20 transition-all tracking-widest"
                    data-testid="register-confirm-pin-input" />
                </div>
              </div>

              <button type="submit" disabled={loading} className="w-full py-4 bg-primary text-white rounded-xl font-semibold hover:bg-primary/90 transition-all disabled:opacity-50 flex items-center justify-center gap-2 shadow-lg" data-testid="register-btn">
                {loading ? <Loader2 className="w-5 h-5 animate-spin" /> : <>Create Account <ChevronRight className="w-5 h-5" /></>}
              </button>

              <p className="text-center text-sm text-muted-foreground">
                Already have an account? <button type="button" onClick={() => navigate("/login")} className="text-primary hover:underline font-medium">Login</button>
              </p>
            </form>
          ) : (
            <form onSubmit={handleVerify} className="space-y-5">
              <button type="button" onClick={() => setStep(1)} className="flex items-center gap-2 text-muted-foreground hover:text-foreground mb-2">
                <ArrowLeft className="w-4 h-4" /> Back
              </button>
              
              <div className="text-center mb-4">
                <div className="w-16 h-16 bg-emerald-500/20 rounded-full flex items-center justify-center mx-auto mb-4">
                  <CreditCard className="w-8 h-8 text-emerald-500" />
                </div>
                <h2 className="text-xl font-semibold">Verify Your {isEmail ? "Email" : "Phone"}</h2>
                <p className="text-muted-foreground mt-2">We sent a code to <span className="font-medium text-foreground">{formData.identifier}</span></p>
              </div>
              
              {/* Countdown Timer */}
              <div className="p-4 bg-muted/50 rounded-xl">
                <CountdownTimer 
                  seconds={OTP_TIMEOUT_SECONDS} 
                  onExpire={handleOtpExpire}
                  label="Code expires in"
                />
              </div>
              
              {devOtp && !otpExpired && (
                <div className="p-4 bg-primary/10 border border-primary/30 rounded-xl text-center">
                  <p className="text-sm text-muted-foreground">Demo verification code:</p>
                  <p className="text-2xl font-mono text-primary font-bold mt-1">{devOtp}</p>
                </div>
              )}
              
              {otpExpired ? (
                <div className="text-center space-y-4">
                  <div className="p-4 bg-red-500/10 border border-red-500/30 rounded-xl">
                    <p className="text-red-500 font-medium">Verification code expired!</p>
                    <p className="text-sm text-muted-foreground mt-1">Request a new code to continue</p>
                  </div>
                  <button 
                    type="button" 
                    onClick={handleResendOtp} 
                    disabled={resending}
                    className="w-full py-4 bg-primary text-white rounded-xl font-semibold hover:bg-primary/90 transition-all disabled:opacity-50 flex items-center justify-center gap-2"
                  >
                    {resending ? <Loader2 className="w-5 h-5 animate-spin" /> : <>Resend Code <RefreshCw className="w-5 h-5" /></>}
                  </button>
                </div>
              ) : (
                <>
                  <div className="flex gap-2 justify-center">
                    {otp.map((digit, index) => (
                      <input key={index} id={`otp-${index}`} type="text" inputMode="numeric" maxLength={1} value={digit}
                        onChange={(e) => handleOtpChange(index, e.target.value)} onKeyDown={(e) => handleOtpKeyDown(index, e)}
                        className="w-12 h-14 text-center text-2xl font-mono bg-input/50 border border-border rounded-lg focus:border-primary focus:ring-2 focus:ring-primary/20 transition-all"
                        data-testid={`otp-input-${index}`} />
                    ))}
                  </div>
                  
                  <button type="submit" disabled={loading} className="w-full py-4 bg-emerald-600 text-white rounded-xl font-semibold hover:bg-emerald-700 transition-all disabled:opacity-50 flex items-center justify-center gap-2 shadow-lg" data-testid="verify-btn">
                    {loading ? <Loader2 className="w-5 h-5 animate-spin" /> : <>Verify & Create Account <Check className="w-5 h-5" /></>}
                  </button>
                  
                  <p className="text-center text-sm text-muted-foreground">
                    Didn't receive the code?{" "}
                    <button type="button" onClick={handleResendOtp} disabled={resending} className="text-primary hover:underline font-medium disabled:opacity-50">
                      {resending ? "Sending..." : "Resend"}
                    </button>
                  </p>
                </>
              )}
            </form>
          )}
        </div>
      </motion.div>
    </div>
  );
};

// ===================== FORGOT PIN PAGE =====================
const ForgotPINPage = () => {
  const [step, setStep] = useState(1); // 1: identifier, 2: verify & reset
  const [identifier, setIdentifier] = useState("");
  const [otp, setOtp] = useState(["", "", "", "", "", ""]);
  const [newPin, setNewPin] = useState("");
  const [confirmPin, setConfirmPin] = useState("");
  const [loading, setLoading] = useState(false);
  const [devOtp, setDevOtp] = useState(null);
  const [otpExpired, setOtpExpired] = useState(false);
  const [resending, setResending] = useState(false);
  const { login } = useAuth();
  const navigate = useNavigate();

  const handleSendCode = async (e) => {
    e.preventDefault();
    if (!identifier.trim()) {
      toast.error("Please enter your email or phone number");
      return;
    }

    setLoading(true);
    try {
      const response = await axios.post(`${API}/auth/forgot-pin`, { identifier });
      toast.success("Reset code sent!");
      if (response.data.dev_otp) setDevOtp(response.data.dev_otp);
      setOtpExpired(false);
      setStep(2);
    } catch (error) {
      toast.error(error.response?.data?.detail || "Failed to send reset code");
    } finally {
      setLoading(false);
    }
  };

  const handleResendCode = async () => {
    setResending(true);
    try {
      const response = await axios.post(`${API}/auth/resend-otp?identifier=${encodeURIComponent(identifier)}`);
      toast.success("New reset code sent!");
      if (response.data.dev_otp) setDevOtp(response.data.dev_otp);
      setOtpExpired(false);
      setOtp(["", "", "", "", "", ""]);
    } catch (error) {
      toast.error(error.response?.data?.detail || "Failed to resend code");
    } finally {
      setResending(false);
    }
  };

  const handleOtpExpire = () => {
    setOtpExpired(true);
    toast.error("Reset code expired! Please request a new one.");
  };

  const handleOtpChange = (index, value) => {
    if (value.length > 1) return;
    const newOtpArr = [...otp];
    newOtpArr[index] = value;
    setOtp(newOtpArr);
    if (value && index < 5) document.getElementById(`reset-otp-${index + 1}`)?.focus();
  };

  const handleResetPIN = async (e) => {
    e.preventDefault();
    if (otpExpired) {
      toast.error("Code expired. Please request a new one.");
      return;
    }
    const code = otp.join("");
    if (code.length !== 6) { toast.error("Please enter the complete code"); return; }
    if (newPin.length < 4 || newPin.length > 6) { toast.error("PIN must be 4-6 digits"); return; }
    if (newPin !== confirmPin) { toast.error("PINs do not match"); return; }

    setLoading(true);
    try {
      const response = await axios.post(`${API}/auth/reset-pin`, { identifier, code, new_pin: newPin });
      login(response.data.access_token, response.data.user);
      toast.success("PIN reset successfully!");
      navigate("/");
    } catch (error) {
      toast.error(error.response?.data?.detail || "Failed to reset PIN");
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="min-h-screen flex items-center justify-center bg-background p-4">
      <div className="absolute inset-0 gradient-primary opacity-30" />
      
      <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="w-full max-w-md relative z-10">
        <div className="text-center mb-8">
          <div className="w-20 h-20 bg-orange-500/20 rounded-2xl flex items-center justify-center mx-auto mb-4 shadow-lg">
            <Shield className="w-10 h-10 text-orange-500" />
          </div>
          <h1 className="text-3xl font-bold text-foreground">Reset PIN</h1>
          <p className="text-muted-foreground mt-2">We'll help you recover your account</p>
        </div>

        <div className="bg-card border border-border/50 rounded-2xl p-8 shadow-xl">
          {step === 1 ? (
            <form onSubmit={handleSendCode} className="space-y-5">
              <div>
                <label className="block text-sm font-medium mb-2 text-muted-foreground">Email or Phone Number</label>
                <div className="relative">
                  <User className="absolute left-4 top-1/2 -translate-y-1/2 w-5 h-5 text-muted-foreground" />
                  <input type="text" value={identifier} onChange={(e) => setIdentifier(e.target.value)}
                    placeholder="Enter your email or phone" className="w-full pl-12 pr-4 py-4 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-2 focus:ring-primary/20 transition-all"
                    data-testid="forgot-identifier-input" />
                </div>
              </div>

              <button type="submit" disabled={loading} className="w-full py-4 bg-orange-500 text-white rounded-xl font-semibold hover:bg-orange-600 transition-all disabled:opacity-50 flex items-center justify-center gap-2 shadow-lg" data-testid="send-reset-code-btn">
                {loading ? <Loader2 className="w-5 h-5 animate-spin" /> : <>Send Reset Code <ChevronRight className="w-5 h-5" /></>}
              </button>

              <button type="button" onClick={() => navigate("/login")} className="w-full py-3 text-muted-foreground hover:text-foreground transition-all flex items-center justify-center gap-2">
                <ArrowLeft className="w-4 h-4" /> Back to Login
              </button>
            </form>
          ) : (
            <form onSubmit={handleResetPIN} className="space-y-5">
              <button type="button" onClick={() => setStep(1)} className="flex items-center gap-2 text-muted-foreground hover:text-foreground mb-2">
                <ArrowLeft className="w-4 h-4" /> Back
              </button>

              {/* Countdown Timer */}
              <div className="p-4 bg-muted/50 rounded-xl">
                <CountdownTimer 
                  seconds={OTP_TIMEOUT_SECONDS} 
                  onExpire={handleOtpExpire}
                  label="Code expires in"
                />
              </div>

              {devOtp && !otpExpired && (
                <div className="p-4 bg-orange-500/10 border border-orange-500/30 rounded-xl text-center">
                  <p className="text-sm text-muted-foreground">Demo reset code:</p>
                  <p className="text-2xl font-mono text-orange-500 font-bold mt-1">{devOtp}</p>
                </div>
              )}

              {otpExpired ? (
                <div className="text-center space-y-4">
                  <div className="p-4 bg-red-500/10 border border-red-500/30 rounded-xl">
                    <p className="text-red-500 font-medium">Reset code expired!</p>
                    <p className="text-sm text-muted-foreground mt-1">Request a new code to continue</p>
                  </div>
                  <button 
                    type="button" 
                    onClick={handleResendCode} 
                    disabled={resending}
                    className="w-full py-4 bg-orange-500 text-white rounded-xl font-semibold hover:bg-orange-600 transition-all disabled:opacity-50 flex items-center justify-center gap-2"
                  >
                    {resending ? <Loader2 className="w-5 h-5 animate-spin" /> : <>Resend Code <RefreshCw className="w-5 h-5" /></>}
                  </button>
                </div>
              ) : (
                <>
                  <div>
                    <label className="block text-sm font-medium mb-2 text-muted-foreground text-center">Enter verification code</label>
                    <div className="flex gap-2 justify-center">
                      {otp.map((digit, index) => (
                        <input key={index} id={`reset-otp-${index}`} type="text" inputMode="numeric" maxLength={1} value={digit}
                          onChange={(e) => handleOtpChange(index, e.target.value)}
                          className="w-12 h-14 text-center text-2xl font-mono bg-input/50 border border-border rounded-lg focus:border-orange-500 focus:ring-2 focus:ring-orange-500/20 transition-all" />
                      ))}
                    </div>
                  </div>

                  <div>
                    <label className="block text-sm font-medium mb-2 text-muted-foreground">New PIN (4-6 digits)</label>
                    <input type="password" inputMode="numeric" maxLength={6} value={newPin} onChange={(e) => setNewPin(e.target.value.replace(/\D/g, ""))}
                      placeholder="Enter new PIN" className="w-full px-4 py-4 bg-input/50 border border-border rounded-xl focus:border-orange-500 focus:ring-2 focus:ring-orange-500/20 transition-all text-center tracking-widest" />
                  </div>

                  <div>
                    <label className="block text-sm font-medium mb-2 text-muted-foreground">Confirm New PIN</label>
                    <input type="password" inputMode="numeric" maxLength={6} value={confirmPin} onChange={(e) => setConfirmPin(e.target.value.replace(/\D/g, ""))}
                      placeholder="Confirm new PIN" className="w-full px-4 py-4 bg-input/50 border border-border rounded-xl focus:border-orange-500 focus:ring-2 focus:ring-orange-500/20 transition-all text-center tracking-widest" />
                  </div>

                  <button type="submit" disabled={loading} className="w-full py-4 bg-orange-500 text-white rounded-xl font-semibold hover:bg-orange-600 transition-all disabled:opacity-50 flex items-center justify-center gap-2 shadow-lg">
                    {loading ? <Loader2 className="w-5 h-5 animate-spin" /> : <>Reset PIN & Login <Check className="w-5 h-5" /></>}
                  </button>
                  
                  <p className="text-center text-sm text-muted-foreground">
                    Didn't receive the code?{" "}
                    <button type="button" onClick={handleResendCode} disabled={resending} className="text-orange-500 hover:underline font-medium disabled:opacity-50">
                      {resending ? "Sending..." : "Resend"}
                    </button>
                  </p>
                </>
              )}
            </form>
          )}
        </div>
      </motion.div>
    </div>
  );
};

// ===================== LAYOUT =====================
const Layout = ({ children }) => {
  const { user, logout } = useAuth();
  const navigate = useNavigate();
  const location = useLocation();
  const [mobileMenuOpen, setMobileMenuOpen] = useState(false);

  const navItems = [
    { path: "/", icon: Home, label: "Home" },
    { path: "/buy", icon: CreditCard, label: "Buy Token" },
    { path: "/wallet", icon: Wallet, label: "Wallet" },
    { path: "/rewards", icon: Gift, label: "Rewards" },
    { path: "/qr", icon: QrCode, label: "QR Codes" },
    { path: "/insights", icon: Target, label: "Insights" },
    { path: "/smart", icon: Sparkles, label: "Smart" },
    { path: "/meters", icon: Gauge, label: "Meters" },
    { path: "/subscriptions", icon: Tv, label: "Subscriptions" },
    { path: "/monitoring", icon: Activity, label: "Monitoring" },
    { path: "/organization", icon: Users, label: "Corporate" },
    { path: "/history", icon: History, label: "History" },
    { path: "/accounts", icon: CreditCard, label: "Saved Meters" },
    { path: "/profile", icon: User, label: "Profile" },
  ];

  if (user?.is_admin) {
    navItems.push({ path: "/admin", icon: Shield, label: "Admin" });
  }

  return (
    <div className="min-h-screen bg-background">
      {/* Desktop Sidebar */}
      <aside className="hidden md:flex fixed left-0 top-0 bottom-0 w-64 bg-card border-r border-border/50 flex-col">
        <div className="p-6 border-b border-border/50">
          <div className="flex items-center gap-3">
            <div className="w-10 h-10 bg-primary/20 rounded-xl flex items-center justify-center">
              <Zap className="w-5 h-5 text-primary" />
            </div>
            <div>
              <h1 className="font-bold text-foreground">My Utilities</h1>
              <p className="text-xs text-muted-foreground">Token Manager</p>
            </div>
          </div>
        </div>

        <nav className="flex-1 p-4 space-y-1 overflow-y-auto">
          {navItems.map((item) => (
            <button key={item.path} onClick={() => navigate(item.path)}
              className={`nav-link w-full ${location.pathname === item.path ? "active" : ""}`}
              data-testid={`nav-${item.label.toLowerCase().replace(" ", "-")}`}>
              <item.icon className="w-5 h-5" />
              {item.label}
            </button>
          ))}
        </nav>

        <div className="p-4 border-t border-border/50 flex-shrink-0">
          <div className="flex items-center justify-between mb-4">
            <div className="flex items-center gap-3">
              <div className="w-10 h-10 bg-secondary rounded-full flex items-center justify-center">
                {user?.is_admin ? <Shield className="w-5 h-5 text-primary" /> : <User className="w-5 h-5 text-muted-foreground" />}
              </div>
              <div className="flex-1 min-w-0">
                <p className="text-sm font-medium truncate">{user?.full_name || "User"}</p>
                <p className="text-xs text-muted-foreground truncate">{user?.phone}</p>
              </div>
            </div>
            <NotificationsDropdown />
          </div>
          <button onClick={logout} className="w-full flex items-center gap-2 px-4 py-2 text-muted-foreground hover:text-red-500 hover:bg-red-500/10 rounded-lg transition-all" data-testid="logout-btn">
            <LogOut className="w-4 h-4" /> Logout
          </button>
        </div>
      </aside>

      {/* Mobile Header */}
      <header className="md:hidden fixed top-0 left-0 right-0 h-16 bg-card/95 backdrop-blur-lg border-b border-border/50 z-40 px-4 flex items-center justify-between">
        <div className="flex items-center gap-3">
          <div className="w-8 h-8 bg-primary/20 rounded-lg flex items-center justify-center">
            <Zap className="w-4 h-4 text-primary" />
          </div>
          <h1 className="font-bold">My Utilities</h1>
        </div>
        <div className="flex items-center gap-2">
          <NotificationsDropdown />
          <button onClick={() => setMobileMenuOpen(!mobileMenuOpen)} className="p-2 hover:bg-muted rounded-lg">
            <Menu className="w-6 h-6" />
          </button>
        </div>
      </header>

      {/* Mobile Menu */}
      <AnimatePresence>
        {mobileMenuOpen && (
          <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }}
            className="md:hidden fixed inset-0 bg-black/60 z-50" onClick={() => setMobileMenuOpen(false)}>
            <motion.div initial={{ x: "100%" }} animate={{ x: 0 }} exit={{ x: "100%" }} transition={{ type: "spring", damping: 25 }}
              className="absolute right-0 top-0 bottom-0 w-64 bg-card border-l border-border/50 flex flex-col" onClick={(e) => e.stopPropagation()}>
              <div className="p-4 border-b border-border/50 flex-shrink-0">
                <p className="font-medium">{user?.full_name || "User"}</p>
                <p className="text-sm text-muted-foreground">{user?.phone}</p>
                {user?.is_admin && <span className="inline-block mt-1 px-2 py-0.5 bg-primary/20 text-primary text-xs rounded">Admin</span>}
              </div>
              <nav className="flex-1 p-4 space-y-1 overflow-y-auto">
                {navItems.map((item) => (
                  <button key={item.path} onClick={() => { navigate(item.path); setMobileMenuOpen(false); }}
                    className={`nav-link w-full ${location.pathname === item.path ? "active" : ""}`}>
                    <item.icon className="w-5 h-5" /> {item.label}
                  </button>
                ))}
              </nav>
              <div className="p-4 border-t border-border/50 flex-shrink-0">
                <button onClick={logout} className="w-full flex items-center gap-2 px-4 py-2 text-red-500 hover:bg-red-500/10 rounded-lg">
                  <LogOut className="w-4 h-4" /> Logout
                </button>
              </div>
            </motion.div>
          </motion.div>
        )}
      </AnimatePresence>

      {/* Mobile Bottom Nav */}
      <nav className="md:hidden mobile-nav">
        <div className="flex items-center justify-around py-2">
          {navItems.slice(0, 5).map((item) => (
            <button key={item.path} onClick={() => navigate(item.path)}
              className={`flex flex-col items-center gap-1 p-2 rounded-lg transition-all ${location.pathname === item.path ? "text-primary" : "text-muted-foreground"}`}>
              <item.icon className="w-5 h-5" />
              <span className="text-xs">{item.label}</span>
            </button>
          ))}
        </div>
      </nav>

      {/* Main Content */}
      <main className="md:ml-64 pt-16 md:pt-0 pb-20 md:pb-0 min-h-screen">
        <div className="p-4 md:p-8">{children}</div>
      </main>
    </div>
  );
};

// ===================== DASHBOARD =====================
const Dashboard = () => {
  const { user } = useAuth();
  const { t } = useLanguage();
  const navigate = useNavigate();
  const [stats, setStats] = useState(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => { fetchStats(); }, []);

  const fetchStats = async () => {
    try {
      const response = await api.get("/dashboard/stats");
      setStats(response.data);
    } catch (error) {
      console.error("Failed to fetch stats:", error);
    } finally {
      setLoading(false);
    }
  };

  const quickActions = [
    { icon: Zap, label: t("electricity"), color: "bg-yellow-500", path: "/buy?provider=ESCOM" },
    { icon: Droplets, label: t("water"), color: "bg-cyan-500", path: "/buy?provider=LWB" },
    { icon: Tv, label: "DStv", color: "bg-blue-600", path: "/buy?provider=DSTV" },
    { icon: Monitor, label: "GOtv", color: "bg-green-600", path: "/buy?provider=GOTV" },
  ];

  if (loading) {
    return (
      <div className="space-y-6">
        <div className="h-8 w-48 loading-shimmer rounded" />
        <div className="bento-grid">
          <div className="bento-large h-64 loading-shimmer rounded-xl" />
          <div className="h-32 loading-shimmer rounded-xl" />
          <div className="h-32 loading-shimmer rounded-xl" />
        </div>
      </div>
    );
  }

  return (
    <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="space-y-6">
      <div>
        <h1 className="text-2xl font-bold">{t("welcome")}{user?.full_name ? ` ${user.full_name.split(" ")[0]}` : ""}!</h1>
        <p className="text-muted-foreground">{t("manageTokens")}</p>
      </div>

      {/* Expiring Subscriptions Alert */}
      {stats?.expiring_subscriptions?.length > 0 && (
        <div className="bg-orange-500/10 border border-orange-500/30 rounded-xl p-4" data-testid="expiring-alert">
          <div className="flex items-start gap-3">
            <div className="w-10 h-10 bg-orange-500/20 rounded-lg flex items-center justify-center flex-shrink-0">
              <RefreshCw className="w-5 h-5 text-orange-500" />
            </div>
            <div className="flex-1">
              <h3 className="font-semibold text-orange-500">Subscription Renewal Reminder</h3>
              <div className="mt-2 space-y-2">
                {stats.expiring_subscriptions.map((sub, idx) => (
                  <div key={idx} className="flex items-center justify-between text-sm">
                    <span className="flex items-center gap-2">
                      <Tv className="w-4 h-4 text-blue-500" />
                      {sub.provider_code} - {sub.account_number}
                    </span>
                    <span className={`font-medium ${sub.days_left <= 1 ? "text-red-500" : "text-orange-500"}`}>
                      {sub.days_left === 0 ? "Expires today!" : `${sub.days_left} days left`}
                    </span>
                  </div>
                ))}
              </div>
              <button onClick={() => navigate("/buy?provider=DSTV")} className="mt-3 px-4 py-2 bg-orange-500 text-white rounded-lg text-sm font-medium hover:bg-orange-600 transition-all">
                Renew Now
              </button>
            </div>
          </div>
        </div>
      )}

      <div className="bento-grid">
        {/* Balance Card */}
        <div className="bento-large bg-card border border-border/50 rounded-2xl p-6 relative overflow-hidden" data-testid="balance-card">
          <div className="absolute inset-0 gradient-primary opacity-30" />
          <div className="relative z-10">
            <p className="text-muted-foreground mb-2">Total Spent</p>
            <h2 className="text-4xl font-bold balance-display mb-4">MWK {(stats?.total_spent || 0).toLocaleString()}</h2>
            <div className="flex items-center gap-4 text-sm">
              <div>
                <p className="text-muted-foreground">Tokens Purchased</p>
                <p className="text-2xl font-semibold">{stats?.total_tokens || 0}</p>
              </div>
              <div>
                <p className="text-muted-foreground">Saved Meters</p>
                <p className="text-2xl font-semibold">{stats?.saved_accounts || 0}</p>
              </div>
            </div>
          </div>
        </div>

        {/* Quick Actions */}
        {quickActions.map((action, idx) => (
          <div key={idx} onClick={() => navigate(action.path)} className="quick-action" data-testid={`quick-action-${action.label.toLowerCase()}`}>
            <div className={`quick-action-icon ${action.color}`}>
              <action.icon className="w-6 h-6 text-white" />
            </div>
            <span className="font-medium">{action.label}</span>
          </div>
        ))}
      </div>

      {/* Recent Transactions */}
      <div className="bg-card border border-border/50 rounded-2xl p-6" data-testid="recent-transactions">
        <div className="flex items-center justify-between mb-4">
          <h3 className="text-lg font-semibold">Recent Transactions</h3>
          <button onClick={() => navigate("/history")} className="text-sm text-primary hover:underline flex items-center gap-1">
            View all <ChevronRight className="w-4 h-4" />
          </button>
        </div>

        {stats?.recent_transactions?.length > 0 ? (
          <div className="space-y-3">
            {stats.recent_transactions.map((tx) => (
              <TransactionItem key={tx.id} transaction={tx} compact />
            ))}
          </div>
        ) : (
          <div className="text-center py-8 text-muted-foreground">
            <History className="w-12 h-12 mx-auto mb-2 opacity-50" />
            <p>No transactions yet</p>
            <button onClick={() => navigate("/buy")} className="mt-2 text-primary hover:underline">Buy your first token</button>
          </div>
        )}
      </div>
    </motion.div>
  );
};

// ===================== ADMIN DASHBOARD =====================
const AdminDashboard = () => {
  const [analytics, setAnalytics] = useState(null);
  const [loading, setLoading] = useState(true);
  const [activeTab, setActiveTab] = useState("overview");

  useEffect(() => { fetchAnalytics(); }, []);

  const fetchAnalytics = async () => {
    try {
      const response = await api.get("/admin/analytics");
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
          <div className="flex items-center justify-between mb-4">
            <h3 className="font-semibold">Recent Transactions</h3>
            <button
              onClick={async () => {
                if (window.confirm("Complete ALL pending transactions? This will generate tokens for all pending payments.")) {
                  try {
                    const res = await api.post("/admin/transactions/complete-all-pending");
                    toast.success(`Completed ${res.data.completed?.length || 0} transactions`);
                    fetchAnalytics();
                  } catch (error) {
                    toast.error("Failed to complete transactions");
                  }
                }
              }}
              className="flex items-center gap-2 px-3 py-1.5 bg-emerald-500/20 text-emerald-500 rounded-lg hover:bg-emerald-500/30 text-sm"
            >
              <CheckCircle className="w-4 h-4" /> Complete All Pending
            </button>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full">
              <thead>
                <tr className="border-b border-border/50">
                  <th className="text-left py-3 px-4 text-muted-foreground font-medium">Reference</th>
                  <th className="text-left py-3 px-4 text-muted-foreground font-medium">Service</th>
                  <th className="text-left py-3 px-4 text-muted-foreground font-medium">Amount</th>
                  <th className="text-left py-3 px-4 text-muted-foreground font-medium">Status</th>
                  <th className="text-left py-3 px-4 text-muted-foreground font-medium">Date</th>
                  <th className="text-left py-3 px-4 text-muted-foreground font-medium">Action</th>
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
                    <td className="py-3 px-4">
                      {tx.status === "pending" ? (
                        <button
                          onClick={async () => {
                            try {
                              const res = await api.post(`/admin/transactions/${tx.id}/complete`);
                              toast.success(`Token generated: ${res.data.token}`);
                              fetchAnalytics();
                            } catch (error) {
                              toast.error("Failed to complete transaction");
                            }
                          }}
                          className="flex items-center gap-1 px-2 py-1 bg-emerald-500/20 text-emerald-500 rounded hover:bg-emerald-500/30 text-xs"
                        >
                          <CheckCircle className="w-3 h-3" /> Complete
                        </button>
                      ) : tx.status === "success" && tx.token ? (
                        <span className="text-xs font-mono text-muted-foreground">{tx.token?.slice(0, 10)}...</span>
                      ) : (
                        <span className="text-xs text-muted-foreground">—</span>
                      )}
                    </td>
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


// ===================== NOTIFICATIONS COMPONENT =====================
const NotificationsDropdown = () => {
  const [notifications, setNotifications] = useState([]);
  const [unreadCount, setUnreadCount] = useState(0);
  const [isOpen, setIsOpen] = useState(false);
  const [loading, setLoading] = useState(false);
  const navigate = useNavigate();

  const fetchNotifications = async () => {
    setLoading(true);
    try {
      const response = await api.get("/notifications");
      setNotifications(response.data.notifications || []);
      setUnreadCount(response.data.unread_count || 0);
    } catch (error) {
      console.error("Failed to fetch notifications:", error);
    } finally {
      setLoading(false);
    }
  };

  const markAsRead = async (notificationId) => {
    try {
      await api.put(`/notifications/${notificationId}/read`);
      setNotifications(prev => prev.map(n => n.id === notificationId ? { ...n, read: true } : n));
      setUnreadCount(prev => Math.max(0, prev - 1));
    } catch (error) {
      console.error("Failed to mark as read:", error);
    }
  };

  const markAllAsRead = async () => {
    try {
      await api.put("/notifications/read-all");
      setNotifications(prev => prev.map(n => ({ ...n, read: true })));
      setUnreadCount(0);
    } catch (error) {
      console.error("Failed to mark all as read:", error);
    }
  };

  const getNotificationIcon = (type) => {
    switch (type) {
      case "payment_success": return <Check className="w-4 h-4 text-emerald-500" />;
      case "payment_failed": return <X className="w-4 h-4 text-red-500" />;
      case "subscription_expiring": return <Clock className="w-4 h-4 text-orange-500" />;
      case "subscription_expired": return <AlertTriangle className="w-4 h-4 text-red-500" />;
      default: return <Bell className="w-4 h-4 text-blue-500" />;
    }
  };

  useEffect(() => {
    fetchNotifications();
    // Poll for new notifications every 30 seconds
    const interval = setInterval(fetchNotifications, 30000);
    return () => clearInterval(interval);
  }, []);

  return (
    <div className="relative">
      <button onClick={() => { setIsOpen(!isOpen); if (!isOpen) fetchNotifications(); }} 
        className="relative p-2 hover:bg-muted rounded-lg transition-all" data-testid="notifications-btn">
        <Bell className="w-5 h-5" />
        {unreadCount > 0 && (
          <span className="absolute -top-1 -right-1 w-5 h-5 bg-red-500 rounded-full text-xs text-white flex items-center justify-center">
            {unreadCount > 9 ? "9+" : unreadCount}
          </span>
        )}
      </button>

      <AnimatePresence>
        {isOpen && (
          <motion.div initial={{ opacity: 0, y: -10 }} animate={{ opacity: 1, y: 0 }} exit={{ opacity: 0, y: -10 }}
            className="absolute right-0 top-12 w-80 bg-card border border-border/50 rounded-xl shadow-xl z-50 overflow-hidden">
            <div className="p-4 border-b border-border/50 flex items-center justify-between">
              <h3 className="font-semibold">Notifications</h3>
              {unreadCount > 0 && (
                <button onClick={markAllAsRead} className="text-xs text-primary hover:underline">Mark all read</button>
              )}
            </div>

            <div className="max-h-80 overflow-y-auto">
              {loading ? (
                <div className="p-8 text-center">
                  <Loader2 className="w-6 h-6 animate-spin mx-auto text-muted-foreground" />
                </div>
              ) : notifications.length > 0 ? (
                notifications.map((notification) => (
                  <div key={notification.id} onClick={() => markAsRead(notification.id)}
                    className={`p-4 border-b border-border/30 last:border-0 cursor-pointer hover:bg-muted/30 transition-all ${!notification.read ? "bg-primary/5" : ""}`}>
                    <div className="flex items-start gap-3">
                      <div className={`w-8 h-8 rounded-lg flex items-center justify-center ${
                        notification.type === "payment_success" ? "bg-emerald-500/20" :
                        notification.type === "payment_failed" ? "bg-red-500/20" :
                        notification.type === "subscription_expiring" ? "bg-orange-500/20" :
                        notification.type === "subscription_expired" ? "bg-red-500/20" : "bg-blue-500/20"
                      }`}>
                        {getNotificationIcon(notification.type)}
                      </div>
                      <div className="flex-1 min-w-0">
                        <p className={`text-sm font-medium ${!notification.read ? "text-foreground" : "text-muted-foreground"}`}>
                          {notification.title}
                        </p>
                        <p className="text-xs text-muted-foreground mt-1 line-clamp-2">{notification.message}</p>
                        
                        {/* Show token prominently for payment success */}
                        {notification.type === "payment_success" && notification.data?.token && (
                          <div className="mt-2 p-2 bg-emerald-500/10 rounded-lg border border-emerald-500/20">
                            <p className="text-xs text-muted-foreground">Your Token:</p>
                            <p className="font-mono text-sm font-bold text-emerald-500 break-all select-all">
                              {notification.data.token}
                            </p>
                            <div className="flex gap-2 mt-2">
                              <button
                                onClick={(e) => {
                                  e.stopPropagation();
                                  navigator.clipboard.writeText(notification.data.token);
                                  toast.success("Token copied!");
                                }}
                                className="flex items-center gap-1 px-2 py-1 text-xs bg-emerald-500/20 text-emerald-500 rounded hover:bg-emerald-500/30"
                              >
                                <Copy className="w-3 h-3" /> Copy
                              </button>
                              <button
                                onClick={(e) => {
                                  e.stopPropagation();
                                  window.open(`${api.defaults.baseURL}/transactions/${notification.data.transaction_id}/receipt`, '_blank');
                                }}
                                className="flex items-center gap-1 px-2 py-1 text-xs bg-blue-500/20 text-blue-500 rounded hover:bg-blue-500/30"
                              >
                                <Download className="w-3 h-3" /> PDF
                              </button>
                            </div>
                          </div>
                        )}
                        
                        <p className="text-xs text-muted-foreground mt-1">
                          {new Date(notification.created_at).toLocaleDateString()}
                        </p>
                      </div>
                      {!notification.read && <div className="w-2 h-2 bg-primary rounded-full flex-shrink-0" />}
                    </div>
                  </div>
                ))
              ) : (
                <div className="p-8 text-center text-muted-foreground">
                  <Bell className="w-8 h-8 mx-auto mb-2 opacity-50" />
                  <p className="text-sm">No notifications yet</p>
                </div>
              )}
            </div>
          </motion.div>
        )}
      </AnimatePresence>
    </div>
  );
};

// ===================== SAVED ACCOUNTS PAGE =====================
const SavedAccountsPage = () => {
  const [accounts, setAccounts] = useState([]);
  const [providers, setProviders] = useState([]);
  const [loading, setLoading] = useState(true);
  const [showAddModal, setShowAddModal] = useState(false);

  useEffect(() => { fetchData(); }, []);

  const fetchData = async () => {
    try {
      const [accountsRes, providersRes] = await Promise.all([api.get("/accounts"), api.get("/providers")]);
      setAccounts(accountsRes.data);
      setProviders(providersRes.data);
    } catch (error) {
      toast.error("Failed to load accounts");
    } finally {
      setLoading(false);
    }
  };

  const handleDelete = async (accountId) => {
    if (!window.confirm("Delete this saved account?")) return;
    try {
      await api.delete(`/accounts/${accountId}`);
      setAccounts((prev) => prev.filter((a) => a.id !== accountId));
      toast.success("Account deleted");
    } catch (error) {
      toast.error("Failed to delete account");
    }
  };

  const getProviderIcon = (provider) => {
    if (!provider) return <CreditCard className="w-6 h-6 text-gray-500" />;
    if (provider.type === "electricity") return <Zap className="w-6 h-6 text-yellow-500" />;
    if (provider.type === "water") return <Droplets className="w-6 h-6 text-cyan-500" />;
    if (provider.type === "tv") return <Tv className="w-6 h-6 text-blue-500" />;
    return <CreditCard className="w-6 h-6 text-gray-500" />;
  };

  if (loading) return <div className="space-y-4"><div className="h-8 w-48 loading-shimmer rounded" /></div>;

  return (
    <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="space-y-6">
      <div className="flex items-center justify-between">
        <h1 className="text-2xl font-bold">Saved Accounts</h1>
        <button onClick={() => setShowAddModal(true)} className="flex items-center gap-2 px-4 py-2 bg-primary text-white rounded-xl hover:bg-primary/90 transition-all" data-testid="add-account-btn">
          <Plus className="w-5 h-5" /> Add Account
        </button>
      </div>

      {accounts.length > 0 ? (
        <div className="grid gap-4">
          {accounts.map((account) => {
            const provider = providers.find((p) => p.code === account.provider_code);
            return (
              <div key={account.id} className="flex items-center gap-4 p-4 bg-card border border-border/50 rounded-xl">
                <div className={`w-12 h-12 rounded-xl flex items-center justify-center ${provider?.type === "electricity" ? "bg-yellow-500/20" : provider?.type === "tv" ? "bg-blue-500/20" : "bg-cyan-500/20"}`}>
                  {getProviderIcon(provider)}
                </div>
                <div className="flex-1 min-w-0">
                  <p className="font-medium">{account.nickname || "Unnamed"}</p>
                  <p className="text-sm text-muted-foreground">{account.provider_code}</p>
                  <p className="text-sm font-mono text-muted-foreground">{account.account_number}</p>
                </div>
                {account.location && <p className="text-sm text-muted-foreground flex items-center gap-1"><MapPin className="w-4 h-4" />{account.location.name}</p>}
                <button onClick={() => handleDelete(account.id)} className="p-2 hover:bg-red-500/10 hover:text-red-500 rounded-lg transition-all">
                  <Trash2 className="w-5 h-5" />
                </button>
              </div>
            );
          })}
        </div>
      ) : (
        <div className="text-center py-12"><Wallet className="w-16 h-16 mx-auto mb-4 text-muted-foreground/50" /><p className="text-muted-foreground mb-4">No saved accounts yet</p></div>
      )}

      {/* Add Account Modal */}
      <AnimatePresence>
        {showAddModal && (
          <AddAccountModal providers={providers} onClose={() => setShowAddModal(false)} onSuccess={(account) => { setAccounts((prev) => [...prev, account]); setShowAddModal(false); }} />
        )}
      </AnimatePresence>
    </motion.div>
  );
};

// ===================== ADD ACCOUNT MODAL =====================
const AddAccountModal = ({ providers, onClose, onSuccess }) => {
  const [formData, setFormData] = useState({ provider_code: "", account_number: "", nickname: "", location: null });
  const [loading, setLoading] = useState(false);
  const selectedProvider = providers.find((p) => p.code === formData.provider_code);

  const handleSubmit = async (e) => {
    e.preventDefault();
    if (!formData.provider_code || !formData.account_number) { toast.error("Please fill required fields"); return; }
    setLoading(true);
    try {
      const response = await api.post("/accounts", formData);
      toast.success("Account saved!");
      onSuccess(response.data);
    } catch (error) {
      toast.error(error.response?.data?.detail || "Failed to save account");
    } finally {
      setLoading(false);
    }
  };

  return (
    <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }} className="modal-backdrop flex items-center justify-center p-4" onClick={onClose}>
      <motion.div initial={{ scale: 0.95, opacity: 0 }} animate={{ scale: 1, opacity: 1 }} exit={{ scale: 0.95, opacity: 0 }} className="bg-card border border-border/50 rounded-2xl w-full max-w-md p-6" onClick={(e) => e.stopPropagation()}>
        <div className="flex items-center justify-between mb-6">
          <h2 className="text-xl font-semibold">Add Account</h2>
          <button onClick={onClose} className="p-2 hover:bg-muted rounded-lg"><X className="w-5 h-5" /></button>
        </div>

        <form onSubmit={handleSubmit} className="space-y-4">
          <div>
            <label className="block text-sm font-medium mb-2">Provider</label>
            <select value={formData.provider_code} onChange={(e) => setFormData((prev) => ({ ...prev, provider_code: e.target.value, location: null }))}
              className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all">
              <option value="">Select provider</option>
              {providers.map((p) => <option key={p.code} value={p.code}>{p.code} - {p.name}</option>)}
            </select>
          </div>

          <div>
            <label className="block text-sm font-medium mb-2">{selectedProvider?.account_label || "Meter Number"}</label>
            <input type="text" value={formData.account_number} onChange={(e) => setFormData((prev) => ({ ...prev, account_number: e.target.value }))} placeholder="Enter number"
              className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all" />
          </div>

          <div>
            <label className="block text-sm font-medium mb-2">Nickname (Optional)</label>
            <input type="text" value={formData.nickname} onChange={(e) => setFormData((prev) => ({ ...prev, nickname: e.target.value }))} placeholder="e.g., Home, Office"
              className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all" />
          </div>

          {selectedProvider?.locations?.length > 0 && (
            <div>
              <label className="block text-sm font-medium mb-2">Location (Optional)</label>
              <select value={formData.location?.code || ""} onChange={(e) => { const loc = selectedProvider.locations.find((l) => l.code === e.target.value); setFormData((prev) => ({ ...prev, location: loc || null })); }}
                className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all">
                <option value="">Select location</option>
                {selectedProvider.locations.map((loc) => <option key={loc.code} value={loc.code}>{loc.name}</option>)}
              </select>
            </div>
          )}

          <button type="submit" disabled={loading} className="w-full py-4 bg-primary text-white rounded-xl font-semibold hover:bg-primary/90 transition-all disabled:opacity-50 flex items-center justify-center gap-2">
            {loading ? <Loader2 className="w-5 h-5 animate-spin" /> : "Save Account"}
          </button>
        </form>
      </motion.div>
    </motion.div>
  );
};

// ===================== PROFILE PAGE =====================
const ProfilePage = () => {
  const { user, updateUser, logout } = useAuth();
  const [formData, setFormData] = useState({ full_name: user?.full_name || "", email: user?.email || "" });
  const [loading, setLoading] = useState(false);
  const [showChangePIN, setShowChangePIN] = useState(false);
  const [pinData, setPinData] = useState({ currentPin: "", newPin: "", confirmPin: "" });
  const [pinLoading, setPinLoading] = useState(false);
  const [settings, setSettings] = useState({
    language: localStorage.getItem("app_language") || "en",
    emailNotifications: true,
    biometricEnabled: localStorage.getItem("biometric_enabled") === "true"
  });
  const [biometricSupported, setBiometricSupported] = useState(false);

  useEffect(() => {
    // Check if WebAuthn is supported
    if (window.PublicKeyCredential) {
      PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable()
        .then(available => setBiometricSupported(available))
        .catch(() => setBiometricSupported(false));
    }
    // Load notification settings
    loadNotificationSettings();
  }, []);

  const loadNotificationSettings = async () => {
    try {
      const response = await api.get("/notifications/settings");
      setSettings(prev => ({
        ...prev,
        emailNotifications: response.data.payment_notifications ?? true
      }));
    } catch (error) {
      console.error("Failed to load settings:", error);
    }
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    setLoading(true);
    try {
      const params = new URLSearchParams();
      if (formData.full_name) params.append("full_name", formData.full_name);
      if (formData.email) params.append("email", formData.email);
      const response = await api.put(`/auth/profile?${params.toString()}`);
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
    if (pinData.newPin.length < 4 || pinData.newPin.length > 6) {
      toast.error("PIN must be 4-6 digits");
      return;
    }
    if (pinData.newPin !== pinData.confirmPin) {
      toast.error("PINs do not match");
      return;
    }
    if (!/^\d+$/.test(pinData.newPin)) {
      toast.error("PIN must contain only numbers");
      return;
    }

    setPinLoading(true);
    try {
      await api.post("/auth/set-pin", { pin: pinData.newPin });
      toast.success("PIN changed successfully!");
      setShowChangePIN(false);
      setPinData({ currentPin: "", newPin: "", confirmPin: "" });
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
  };

  const handleBiometricToggle = async () => {
    if (!biometricSupported) {
      toast.error("Biometric authentication not supported on this device");
      return;
    }

    if (!settings.biometricEnabled) {
      try {
        // Register biometric credential
        const challenge = new Uint8Array(32);
        crypto.getRandomValues(challenge);
        
        const credential = await navigator.credentials.create({
          publicKey: {
            challenge,
            rp: { name: "My Utilities", id: window.location.hostname },
            user: {
              id: new TextEncoder().encode(user.id),
              name: user.phone,
              displayName: user.full_name || user.phone
            },
            pubKeyCredParams: [
              { alg: -7, type: "public-key" },
              { alg: -257, type: "public-key" }
            ],
            authenticatorSelection: {
              authenticatorAttachment: "platform",
              userVerification: "required"
            },
            timeout: 60000
          }
        });

        if (credential) {
          localStorage.setItem("biometric_enabled", "true");
          localStorage.setItem("biometric_credential_id", btoa(String.fromCharCode(...new Uint8Array(credential.rawId))));
          setSettings(prev => ({ ...prev, biometricEnabled: true }));
          toast.success("Biometric authentication enabled!");
        }
      } catch (error) {
        console.error("Biometric setup failed:", error);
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
      const newValue = !settings.emailNotifications;
      await api.put(`/notifications/settings?payment_notifications=${newValue}&expiry_notifications=${newValue}`);
      setSettings(prev => ({ ...prev, emailNotifications: newValue }));
      toast.success(newValue ? "Email notifications enabled" : "Email notifications disabled");
    } catch (error) {
      toast.error("Failed to update notification settings");
    }
  };

  const languages = [
    { code: "en", name: "English", flag: "🇬🇧" },
    { code: "ny", name: "Chichewa", flag: "🇲🇼" },
    { code: "de", name: "Deutsch", flag: "🇩🇪" }
  ];

  return (
    <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="max-w-lg mx-auto space-y-6">
      <h1 className="text-2xl font-bold">Profile</h1>

      {/* User Info Card */}
      <div className="bg-card border border-border/50 rounded-2xl p-6">
        <div className="flex items-center gap-4 mb-6 pb-6 border-b border-border/50">
          <div className="w-16 h-16 bg-primary/20 rounded-full flex items-center justify-center">
            {user?.is_admin ? <Shield className="w-8 h-8 text-primary" /> : <User className="w-8 h-8 text-primary" />}
          </div>
          <div>
            <p className="font-semibold text-lg">{user?.full_name || "User"}</p>
            <p className="text-muted-foreground">{user?.phone}</p>
            {user?.is_admin && <span className="inline-block mt-1 px-2 py-0.5 bg-primary/20 text-primary text-xs rounded">Admin</span>}
          </div>
        </div>

        <form onSubmit={handleSubmit} className="space-y-4">
          <div>
            <label className="block text-sm font-medium mb-2">Full Name</label>
            <input type="text" value={formData.full_name} onChange={(e) => setFormData((prev) => ({ ...prev, full_name: e.target.value }))} placeholder="Enter your full name"
              className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all" />
          </div>

          <div>
            <label className="block text-sm font-medium mb-2">Email (for notifications)</label>
            <input type="email" value={formData.email} onChange={(e) => setFormData((prev) => ({ ...prev, email: e.target.value }))} placeholder="Enter your email"
              className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all" />
          </div>

          <button type="submit" disabled={loading} className="w-full py-4 bg-primary text-white rounded-xl font-semibold hover:bg-primary/90 transition-all disabled:opacity-50 flex items-center justify-center gap-2">
            {loading ? <Loader2 className="w-5 h-5 animate-spin" /> : "Update Profile"}
          </button>
        </form>
      </div>

      {/* Security Settings */}
      <div className="bg-card border border-border/50 rounded-2xl p-6">
        <h2 className="font-semibold mb-4 flex items-center gap-2">
          <Shield className="w-5 h-5 text-primary" /> Security
        </h2>

        <div className="space-y-4">
          {/* Change PIN */}
          <div className="flex items-center justify-between py-3 border-b border-border/30">
            <div className="flex items-center gap-3">
              <div className="w-10 h-10 bg-blue-500/20 rounded-lg flex items-center justify-center">
                <Settings className="w-5 h-5 text-blue-500" />
              </div>
              <div>
                <p className="font-medium">Change PIN</p>
                <p className="text-sm text-muted-foreground">Update your login PIN</p>
              </div>
            </div>
            <button onClick={() => setShowChangePIN(!showChangePIN)} className="px-4 py-2 bg-primary/10 text-primary rounded-lg text-sm font-medium hover:bg-primary/20 transition-all" data-testid="change-pin-btn">
              {showChangePIN ? "Cancel" : "Change"}
            </button>
          </div>

          {showChangePIN && (
            <motion.form initial={{ opacity: 0, height: 0 }} animate={{ opacity: 1, height: "auto" }} exit={{ opacity: 0, height: 0 }} onSubmit={handleChangePIN} className="space-y-3 pt-2">
              <input type="password" inputMode="numeric" maxLength={6} value={pinData.newPin} onChange={(e) => setPinData(prev => ({ ...prev, newPin: e.target.value.replace(/\D/g, "") }))}
                placeholder="New PIN (4-6 digits)" className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary text-center tracking-widest" data-testid="new-pin-input" />
              <input type="password" inputMode="numeric" maxLength={6} value={pinData.confirmPin} onChange={(e) => setPinData(prev => ({ ...prev, confirmPin: e.target.value.replace(/\D/g, "") }))}
                placeholder="Confirm new PIN" className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary text-center tracking-widest" data-testid="confirm-pin-input" />
              <button type="submit" disabled={pinLoading} className="w-full py-3 bg-blue-600 text-white rounded-xl font-medium hover:bg-blue-700 transition-all disabled:opacity-50 flex items-center justify-center gap-2" data-testid="save-pin-btn">
                {pinLoading ? <Loader2 className="w-4 h-4 animate-spin" /> : "Save New PIN"}
              </button>
            </motion.form>
          )}

          {/* Biometric Auth */}
          <div className="flex items-center justify-between py-3 border-b border-border/30">
            <div className="flex items-center gap-3">
              <div className={`w-10 h-10 rounded-lg flex items-center justify-center ${biometricSupported ? "bg-emerald-500/20" : "bg-gray-500/20"}`}>
                <Shield className={`w-5 h-5 ${biometricSupported ? "text-emerald-500" : "text-gray-500"}`} />
              </div>
              <div>
                <p className="font-medium">Biometric Login</p>
                <p className="text-sm text-muted-foreground">
                  {biometricSupported ? "Use fingerprint or face to login" : "Not supported on this device"}
                </p>
              </div>
            </div>
            <button onClick={handleBiometricToggle} disabled={!biometricSupported}
              className={`relative w-12 h-6 rounded-full transition-all ${settings.biometricEnabled ? "bg-emerald-500" : "bg-muted"} ${!biometricSupported && "opacity-50 cursor-not-allowed"}`} data-testid="biometric-toggle">
              <div className={`absolute w-5 h-5 bg-white rounded-full top-0.5 transition-all ${settings.biometricEnabled ? "left-6" : "left-0.5"}`} />
            </button>
          </div>
        </div>
      </div>

      {/* Notification Settings */}
      <div className="bg-card border border-border/50 rounded-2xl p-6">
        <h2 className="font-semibold mb-4 flex items-center gap-2">
          <Bell className="w-5 h-5 text-primary" /> Notifications
        </h2>

        <div className="space-y-4">
          <div className="flex items-center justify-between py-3">
            <div className="flex items-center gap-3">
              <div className="w-10 h-10 bg-orange-500/20 rounded-lg flex items-center justify-center">
                <Bell className="w-5 h-5 text-orange-500" />
              </div>
              <div>
                <p className="font-medium">Email Notifications</p>
                <p className="text-sm text-muted-foreground">Payment & subscription alerts</p>
              </div>
            </div>
            <button onClick={handleEmailNotificationToggle}
              className={`relative w-12 h-6 rounded-full transition-all ${settings.emailNotifications ? "bg-emerald-500" : "bg-muted"}`} data-testid="email-notif-toggle">
              <div className={`absolute w-5 h-5 bg-white rounded-full top-0.5 transition-all ${settings.emailNotifications ? "left-6" : "left-0.5"}`} />
            </button>
          </div>
        </div>
      </div>

      {/* Appearance Settings */}
      <div className="bg-card border border-border/50 rounded-2xl p-6">
        <h2 className="font-semibold mb-4 flex items-center gap-2">
          <Sun className="w-5 h-5 text-primary" /> Appearance
        </h2>

        <ThemeToggle />
      </div>

      {/* Language Settings */}
      <div className="bg-card border border-border/50 rounded-2xl p-6">
        <h2 className="font-semibold mb-4 flex items-center gap-2">
          <MapPin className="w-5 h-5 text-primary" /> Language / Region
        </h2>

        <div className="grid grid-cols-3 gap-3">
          {languages.map((lang) => (
            <button key={lang.code} onClick={() => handleLanguageChange(lang.code)}
              className={`p-4 rounded-xl border transition-all flex flex-col items-center gap-2 ${settings.language === lang.code ? "bg-primary/10 border-primary" : "bg-card border-border hover:border-primary/50"}`} data-testid={`lang-${lang.code}`}>
              <span className="text-2xl">{lang.flag}</span>
              <span className={`text-sm font-medium ${settings.language === lang.code ? "text-primary" : ""}`}>{lang.name}</span>
            </button>
          ))}
        </div>
      </div>

      {/* Logout Button */}
      <button onClick={logout} className="w-full py-4 bg-red-500/10 text-red-500 border border-red-500/30 rounded-xl font-semibold hover:bg-red-500/20 transition-all flex items-center justify-center gap-2" data-testid="logout-btn">
        <LogOut className="w-5 h-5" /> Logout
      </button>
    </motion.div>
  );
};

// Theme Toggle Component
const ThemeToggle = () => {
  const { theme, toggleTheme } = useTheme();
  
  return (
    <div className="flex items-center justify-between py-3">
      <div className="flex items-center gap-3">
        <div className={`w-10 h-10 rounded-lg flex items-center justify-center ${theme === "dark" ? "bg-indigo-500/20" : "bg-yellow-500/20"}`}>
          {theme === "dark" ? <Moon className="w-5 h-5 text-indigo-500" /> : <Sun className="w-5 h-5 text-yellow-500" />}
        </div>
        <div>
          <p className="font-medium">Dark Mode</p>
          <p className="text-sm text-muted-foreground">
            {theme === "dark" ? "Dark theme enabled" : "Light theme enabled"}
          </p>
        </div>
      </div>
      <button onClick={toggleTheme}
        className={`relative w-12 h-6 rounded-full transition-all ${theme === "dark" ? "bg-indigo-500" : "bg-muted"}`} data-testid="theme-toggle">
        <div className={`absolute w-5 h-5 bg-white rounded-full top-0.5 transition-all ${theme === "dark" ? "left-6" : "left-0.5"}`} />
      </button>
    </div>
  );
};

// ===================== PAYMENT CALLBACK PAGE =====================
const PaymentCallbackPage = () => {
  const [status, setStatus] = useState("checking");
  const [transaction, setTransaction] = useState(null);
  const navigate = useNavigate();
  const { user } = useAuth();

  useEffect(() => { checkPaymentStatus(); }, []);

  const checkPaymentStatus = async () => {
    const params = new URLSearchParams(window.location.search);
    const txId = params.get("tx");
    const payStatus = params.get("status");
    
    if (!txId) {
      if (payStatus === "successful" || payStatus === "success") setStatus("success");
      else setStatus("error");
      return;
    }

    try {
      let attempts = 0;
      const pollStatus = async () => {
        try {
          const response = await axios.get(`${API}/transactions/status/${txId}`);
          const tx = response.data;
          if (tx.status === "success") { setTransaction(tx); setStatus("success"); return true; }
          if (tx.status === "failed") { setStatus("failed"); return true; }
          if (attempts >= 10) {
            if (payStatus === "successful" || payStatus === "success") { setTransaction(tx); setStatus("success"); }
            else setStatus("pending");
            return true;
          }
          attempts++;
          return false;
        } catch (error) {
          if (attempts >= 10) {
            if (payStatus === "successful" || payStatus === "success") setStatus("success");
            else setStatus("pending");
            return true;
          }
          attempts++;
          return false;
        }
      };

      const done = await pollStatus();
      if (!done) {
        const interval = setInterval(async () => { if (await pollStatus()) clearInterval(interval); }, 2000);
        setTimeout(() => clearInterval(interval), 20000);
      }
    } catch (error) {
      if (payStatus === "successful" || payStatus === "success") setStatus("success");
      else setStatus("error");
    }
  };

  return (
    <div className="min-h-screen flex items-center justify-center p-4 bg-background">
      <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="w-full max-w-md text-center space-y-6">
        {status === "checking" && (
          <><Loader2 className="w-16 h-16 animate-spin text-primary mx-auto" /><h2 className="text-xl font-semibold">Verifying Payment...</h2></>
        )}
        {status === "success" && (
          <>
            <div className="w-20 h-20 bg-emerald-500/20 rounded-full flex items-center justify-center mx-auto"><Check className="w-10 h-10 text-emerald-500" /></div>
            <h2 className="text-2xl font-bold">Payment Successful!</h2>
            {transaction?.token && (
              <div className="token-card rounded-2xl p-6 space-y-4">
                <p className="text-sm text-muted-foreground">Your Token</p>
                <p className="token-value">{transaction.token}</p>
                <div className="grid grid-cols-2 gap-3">
                  <button onClick={() => { navigator.clipboard.writeText(transaction.token); toast.success("Token copied!"); }} className="py-3 bg-muted rounded-xl font-medium flex items-center justify-center gap-2">
                    <Copy className="w-4 h-4" /> Copy Token
                  </button>
                  <button onClick={() => window.open(`${API}/transactions/${transaction.id}/receipt`, '_blank')} className="py-3 bg-primary/20 text-primary rounded-xl font-medium flex items-center justify-center gap-2">
                    <Download className="w-4 h-4" /> Download PDF
                  </button>
                </div>
                {transaction.provider_code && (
                  <div className="text-xs text-muted-foreground mt-2 space-y-1">
                    <p>Provider: {transaction.provider_code}</p>
                    <p>Account: {transaction.account_number}</p>
                    <p>Amount: MWK {transaction.amount?.toLocaleString()}</p>
                  </div>
                )}
              </div>
            )}
            <button onClick={() => navigate(user ? "/" : "/login")} className="px-6 py-3 bg-primary text-white rounded-xl font-medium">{user ? "Go to Dashboard" : "Login"}</button>
          </>
        )}
        {status === "failed" && (
          <>
            <div className="w-20 h-20 bg-red-500/20 rounded-full flex items-center justify-center mx-auto"><X className="w-10 h-10 text-red-500" /></div>
            <h2 className="text-2xl font-bold">Payment Failed</h2>
            <button onClick={() => navigate(user ? "/buy" : "/login")} className="px-6 py-3 bg-primary text-white rounded-xl font-medium">Try Again</button>
          </>
        )}
        {status === "pending" && (
          <>
            <div className="w-20 h-20 bg-yellow-500/20 rounded-full flex items-center justify-center mx-auto"><RefreshCw className="w-10 h-10 text-yellow-500" /></div>
            <h2 className="text-2xl font-bold">Payment Pending</h2>
            <button onClick={() => navigate(user ? "/history" : "/login")} className="px-6 py-3 bg-primary text-white rounded-xl font-medium">View History</button>
          </>
        )}
        {status === "error" && (
          <>
            <div className="w-20 h-20 bg-red-500/20 rounded-full flex items-center justify-center mx-auto"><X className="w-10 h-10 text-red-500" /></div>
            <h2 className="text-2xl font-bold">Something Went Wrong</h2>
            <button onClick={() => navigate(user ? "/" : "/login")} className="px-6 py-3 bg-primary text-white rounded-xl font-medium">Go Back</button>
          </>
        )}
      </motion.div>
    </div>
  );
};

// ===================== MAIN APP =====================
function App() {
  return (
    <ThemeProvider>
      <LanguageProvider>
        <AuthProvider>
          <div className="App">
            <ToasterWithTheme />
            <BrowserRouter>
              <Routes>
                {/* Public Routes */}
                <Route path="/welcome" element={<LandingPage />} />
                <Route path="/login" element={<LoginPage />} />
                <Route path="/register" element={<RegisterPage />} />
                <Route path="/forgot-pin" element={<ForgotPINPage />} />
                
                {/* Protected Routes */}
                <Route path="/" element={<ProtectedRoute><Layout><Dashboard /></Layout></ProtectedRoute>} />
                <Route path="/buy" element={<ProtectedRoute><Layout><BuyTokenPage /></Layout></ProtectedRoute>} />
                <Route path="/history" element={<ProtectedRoute><Layout><HistoryPage /></Layout></ProtectedRoute>} />
                <Route path="/accounts" element={<ProtectedRoute><Layout><SavedAccountsPage /></Layout></ProtectedRoute>} />
                <Route path="/meters" element={<ProtectedRoute><Layout><MeterDashboardPage /></Layout></ProtectedRoute>} />
                <Route path="/subscriptions" element={<ProtectedRoute><Layout><SubscriptionDashboardPage /></Layout></ProtectedRoute>} />
                <Route path="/monitoring" element={<ProtectedRoute><Layout><RealTimeMonitoringPage /></Layout></ProtectedRoute>} />
                <Route path="/organization" element={<ProtectedRoute><Layout><OrganizationDashboardPage /></Layout></ProtectedRoute>} />
                <Route path="/smart" element={<ProtectedRoute><Layout><SmartAutomationPage /></Layout></ProtectedRoute>} />
                <Route path="/profile" element={<ProtectedRoute><Layout><ProfilePage /></Layout></ProtectedRoute>} />
                <Route path="/wallet" element={<ProtectedRoute><Layout><WalletPage /></Layout></ProtectedRoute>} />
                <Route path="/rewards" element={<ProtectedRoute><Layout><RewardsPage /></Layout></ProtectedRoute>} />
                <Route path="/qr" element={<ProtectedRoute><Layout><QRCodePage /></Layout></ProtectedRoute>} />
                <Route path="/insights" element={<ProtectedRoute><Layout><InsightsPage /></Layout></ProtectedRoute>} />
                <Route path="/admin" element={<AdminRoute><Layout><AdminDashboard /></Layout></AdminRoute>} />
                <Route path="/payment/callback" element={<PaymentCallbackPage />} />
                <Route path="*" element={<Navigate to="/welcome" replace />} />
              </Routes>
            </BrowserRouter>
          </div>
        </AuthProvider>
      </LanguageProvider>
    </ThemeProvider>
  );
}

// Toaster component with theme awareness
const ToasterWithTheme = () => {
  const { theme } = useTheme();
  return (
    <Toaster 
      position="top-center" 
      toastOptions={{ 
        style: theme === "dark" 
          ? { background: "#18181b", color: "#fafafa", border: "1px solid #27272a" }
          : { background: "#ffffff", color: "#09090b", border: "1px solid #e4e4e7" }
      }} 
    />
  );
};

export default App;
