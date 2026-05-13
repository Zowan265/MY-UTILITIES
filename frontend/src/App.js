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

// ===================== BUY TOKEN PAGE =====================
const BuyTokenPage = () => {
  const [providers, setProviders] = useState([]);
  const [selectedProvider, setSelectedProvider] = useState(null);
  const [savedAccounts, setSavedAccounts] = useState([]);
  const [step, setStep] = useState(1);
  const [loading, setLoading] = useState(true);
  const [processing, setProcessing] = useState(false);
  const [validating, setValidating] = useState(false);
  const [validationResult, setValidationResult] = useState(null);
  const [formData, setFormData] = useState({ account_number: "", amount: "", location: null, useGPS: false, package: null });
  const [transaction, setTransaction] = useState(null);
  const navigate = useNavigate();

  // Map provider codes to PayChangu biller IDs
  const billerMapping = {
    "ESCOM": "escom",
    "LWB": "llwb",
    "BWB": "blwb",
    "NRWB": "nrwb",
    "MRA": "mra",
    "MASM": "masm"
  };

  useEffect(() => { fetchData(); }, []);

  const fetchData = async () => {
    try {
      const [providersRes, accountsRes] = await Promise.all([api.get("/providers"), api.get("/accounts")]);
      setProviders(providersRes.data);
      setSavedAccounts(accountsRes.data);
      
      const params = new URLSearchParams(window.location.search);
      const providerCode = params.get("provider");
      if (providerCode) {
        const provider = providersRes.data.find((p) => p.code === providerCode);
        if (provider) { setSelectedProvider(provider); setStep(2); }
      }
    } catch (error) {
      toast.error("Failed to load data");
    } finally {
      setLoading(false);
    }
  };

  const handleGetLocation = () => {
    if (navigator.geolocation) {
      navigator.geolocation.getCurrentPosition(
        (position) => {
          if (selectedProvider?.locations?.length > 0) {
            let nearest = selectedProvider.locations[0];
            let minDist = Infinity;
            selectedProvider.locations.forEach((loc) => {
              const dist = Math.sqrt(Math.pow(position.coords.latitude - loc.latitude, 2) + Math.pow(position.coords.longitude - loc.longitude, 2));
              if (dist < minDist) { minDist = dist; nearest = loc; }
            });
            setFormData((prev) => ({ ...prev, location: nearest, useGPS: true }));
            toast.success(`Location detected: ${nearest.name}`);
          }
        },
        () => toast.error("Could not get your location")
      );
    }
  };

  const handleSelectPackage = (pkg) => {
    setFormData((prev) => ({ ...prev, package: pkg, amount: pkg.price.toString() }));
  };

  const validateAccount = async () => {
    const billerId = billerMapping[selectedProvider.code];
    if (!billerId) {
      // Provider not in PayChangu Bills API, skip validation
      return { success: true, skipped: true };
    }

    try {
      const response = await api.post("/paychangu/validate", {
        biller_id: billerId,
        account_number: formData.account_number,
        amount: parseFloat(formData.amount) || undefined
      });
      return response.data;
    } catch (error) {
      return { success: false, message: error.response?.data?.detail || "Validation failed" };
    }
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    if (!formData.account_number || !formData.amount) { toast.error("Please fill all required fields"); return; }
    if (selectedProvider?.type === "tv" && !formData.package) { toast.error("Please select a package"); return; }
    
    // Validate account with PayChangu if applicable
    const billerId = billerMapping[selectedProvider.code];
    if (billerId && selectedProvider.type !== "tv") {
      setValidating(true);
      const validation = await validateAccount();
      setValidating(false);
      
      if (!validation.skipped) {
        setValidationResult(validation);
        if (!validation.success && !validation.valid) {
          toast.error(validation.message || "Account validation failed");
          return;
        }
        if (validation.valid && validation.data?.customer_name) {
          toast.success(`Account verified: ${validation.data.customer_name}`);
        }
      }
    }
    
    setStep(3);
  };

  const handleConfirmPayment = async () => {
    setProcessing(true);
    try {
      const txRes = await api.post("/transactions", {
        provider_code: selectedProvider.code,
        account_number: formData.account_number,
        amount: parseFloat(formData.amount),
        location: formData.location,
        package_name: formData.package?.name || null,
      });

      const payRes = await api.post(`/payments/initiate?transaction_id=${txRes.data.id}`);
      
      if (payRes.data.payment_url) {
        toast.success("Redirecting to payment...");
        window.location.href = payRes.data.payment_url;
      } else if (payRes.data.success && payRes.data.transaction) {
        setTransaction(payRes.data.transaction);
        setStep(4);
        toast.success("Payment successful!");
      }
    } catch (error) {
      toast.error(error.response?.data?.detail || "Payment failed");
      setProcessing(false);
    }
  };

  const getProviderIcon = (provider) => {
    if (provider.type === "electricity") return <Zap className="w-6 h-6 text-yellow-500" />;
    if (provider.type === "water") return <Droplets className="w-6 h-6 text-cyan-500" />;
    if (provider.type === "tv") return <Tv className="w-6 h-6 text-blue-500" />;
    return <CreditCard className="w-6 h-6 text-gray-500" />;
  };

  const getProviderColor = (provider) => {
    if (provider.type === "electricity") return "bg-yellow-500/20";
    if (provider.type === "water") return "bg-cyan-500/20";
    if (provider.type === "tv") return "bg-blue-500/20";
    return "bg-gray-500/20";
  };

  if (loading) return <div className="space-y-6"><div className="h-8 w-48 loading-shimmer rounded" /></div>;

  return (
    <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="max-w-2xl mx-auto">
      {/* Progress */}
      <div className="flex items-center gap-2 mb-8">
        {["Provider", "Details", "Confirm", "Done"].map((label, idx) => (
          <React.Fragment key={idx}>
            <div className={`flex items-center gap-2 ${step > idx ? "text-primary" : "text-muted-foreground"}`}>
              <div className={`w-8 h-8 rounded-full flex items-center justify-center text-sm font-medium ${step > idx ? "bg-primary text-white" : step === idx + 1 ? "bg-primary/20 text-primary" : "bg-muted"}`}>
                {step > idx + 1 ? <Check className="w-4 h-4" /> : idx + 1}
              </div>
              <span className="hidden sm:inline text-sm">{label}</span>
            </div>
            {idx < 3 && <div className={`flex-1 h-0.5 ${step > idx + 1 ? "bg-primary" : "bg-muted"}`} />}
          </React.Fragment>
        ))}
      </div>

      {/* Step 1: Select Provider */}
      {step === 1 && (
        <div className="space-y-6">
          <h2 className="text-xl font-semibold">Select Service Provider</h2>
          
          {["electricity", "water", "tv"].map(type => {
            const typeProviders = providers.filter(p => p.type === type);
            if (typeProviders.length === 0) return null;
            return (
              <div key={type}>
                <h3 className="text-sm font-medium text-muted-foreground mb-3 flex items-center gap-2">
                  {type === "electricity" && <><Zap className="w-4 h-4 text-yellow-500" /> Electricity</>}
                  {type === "water" && <><Droplets className="w-4 h-4 text-cyan-500" /> Water</>}
                  {type === "tv" && <><Tv className="w-4 h-4 text-blue-500" /> TV Subscriptions</>}
                </h3>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                  {typeProviders.map((provider) => (
                    <button key={provider.code} onClick={() => { setSelectedProvider(provider); setFormData(prev => ({ ...prev, package: null, amount: "" })); setStep(2); }}
                      className="p-6 bg-card border border-border/50 rounded-xl text-left hover:border-primary/50 transition-all" data-testid={`provider-${provider.code}`}>
                      <div className={`w-12 h-12 rounded-xl flex items-center justify-center mb-4 ${getProviderColor(provider)}`}>
                        {getProviderIcon(provider)}
                      </div>
                      <h3 className="font-semibold mb-1">{provider.code}</h3>
                      <p className="text-sm text-muted-foreground line-clamp-2">{provider.name}</p>
                      {provider.packages && <p className="text-xs text-blue-400 mt-2">{provider.packages.length} packages</p>}
                    </button>
                  ))}
                </div>
              </div>
            );
          })}
        </div>
      )}

      {/* Step 2: Enter Details */}
      {step === 2 && selectedProvider && (
        <div className="space-y-6">
          <button onClick={() => { setStep(1); setSelectedProvider(null); setFormData({ account_number: "", amount: "", location: null, useGPS: false, package: null }); }} className="flex items-center gap-2 text-muted-foreground hover:text-foreground">
            <ArrowLeft className="w-4 h-4" /> Back
          </button>

          <div className="flex items-center gap-4">
            <div className={`w-12 h-12 rounded-xl flex items-center justify-center ${getProviderColor(selectedProvider)}`}>
              {getProviderIcon(selectedProvider)}
            </div>
            <div>
              <h2 className="text-xl font-semibold">{selectedProvider.code}</h2>
              <p className="text-sm text-muted-foreground">{selectedProvider.name}</p>
            </div>
          </div>

          {/* Saved Accounts */}
          {savedAccounts.filter((a) => a.provider_code === selectedProvider.code).length > 0 && (
            <div>
              <h3 className="text-sm font-medium text-muted-foreground mb-2">Saved Accounts</h3>
              <div className="flex flex-wrap gap-2">
                {savedAccounts.filter((a) => a.provider_code === selectedProvider.code).map((account) => (
                  <button key={account.id} onClick={() => setFormData((prev) => ({ ...prev, account_number: account.account_number, location: account.location }))}
                    className={`px-4 py-2 rounded-lg border text-sm transition-all ${formData.account_number === account.account_number ? "bg-primary/20 border-primary text-primary" : "bg-card border-border hover:border-primary/50"}`}>
                    {account.nickname || account.account_number}
                  </button>
                ))}
              </div>
            </div>
          )}

          <form onSubmit={handleSubmit} className="space-y-4">
            <div>
              <label className="block text-sm font-medium mb-2">{selectedProvider.account_label || "Meter Number"}</label>
              <input type="text" value={formData.account_number} onChange={(e) => setFormData((prev) => ({ ...prev, account_number: e.target.value }))}
                placeholder={`Enter ${(selectedProvider.account_label || "meter number").toLowerCase()}`}
                className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all" data-testid="meter-input" />
            </div>

            {/* Package Selection for TV */}
            {selectedProvider.type === "tv" && selectedProvider.packages && (
              <div>
                <label className="block text-sm font-medium mb-2">Select Package</label>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  {selectedProvider.packages.map((pkg) => (
                    <button key={pkg.code} type="button" onClick={() => handleSelectPackage(pkg)}
                      className={`p-4 rounded-xl border text-left transition-all ${formData.package?.code === pkg.code ? "bg-blue-500/20 border-blue-500 text-blue-400" : "bg-card border-border hover:border-blue-500/50"}`} data-testid={`package-${pkg.code}`}>
                      <p className="font-medium">{pkg.name}</p>
                      <p className="text-lg font-bold mt-1">MWK {pkg.price.toLocaleString()}</p>
                    </button>
                  ))}
                </div>
              </div>
            )}

            {/* Amount for utilities */}
            {selectedProvider.type !== "tv" && (
              <div>
                <label className="block text-sm font-medium mb-2">Amount (MWK)</label>
                <input type="number" value={formData.amount} onChange={(e) => setFormData((prev) => ({ ...prev, amount: e.target.value }))}
                  placeholder="Enter amount" min="100" step="100"
                  className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all" data-testid="amount-input" />
                <div className="flex flex-wrap gap-2 mt-2">
                  {[1000, 2000, 5000, 10000].map((amt) => (
                    <button key={amt} type="button" onClick={() => setFormData((prev) => ({ ...prev, amount: amt.toString() }))} className="px-3 py-1 text-sm bg-muted rounded-lg hover:bg-muted/80 transition-all">
                      MWK {amt.toLocaleString()}
                    </button>
                  ))}
                </div>
              </div>
            )}

            {/* Location */}
            {selectedProvider.type !== "tv" && selectedProvider.locations?.length > 0 && (
              <div>
                <label className="block text-sm font-medium mb-2">Location</label>
                <div className="flex gap-2 mb-2">
                  <button type="button" onClick={handleGetLocation} className="flex items-center gap-2 px-4 py-2 bg-muted rounded-lg hover:bg-muted/80 transition-all">
                    <MapPin className="w-4 h-4" /> Detect Location
                  </button>
                </div>
                <select value={formData.location?.code || ""} onChange={(e) => { const loc = selectedProvider.locations.find((l) => l.code === e.target.value); setFormData((prev) => ({ ...prev, location: loc, useGPS: false })); }}
                  className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all" data-testid="location-select">
                  <option value="">Select location</option>
                  {selectedProvider.locations.map((loc) => <option key={loc.code} value={loc.code}>{loc.name}</option>)}
                </select>
                {formData.location && <p className="text-sm text-emerald-500 mt-2 flex items-center gap-1"><MapPin className="w-4 h-4" />{formData.useGPS ? "GPS: " : ""}{formData.location.name}</p>}
              </div>
            )}

            <button type="submit" disabled={validating} className="w-full py-4 bg-primary text-white rounded-xl font-semibold hover:bg-primary/90 transition-all disabled:opacity-50 flex items-center justify-center gap-2" data-testid="continue-btn">
              {validating ? <><Loader2 className="w-5 h-5 animate-spin" />Validating Account...</> : "Continue"}
            </button>
          </form>
        </div>
      )}

      {/* Step 3: Confirmation */}
      {step === 3 && (
        <div className="space-y-6">
          <button onClick={() => { setStep(2); setValidationResult(null); }} className="flex items-center gap-2 text-muted-foreground hover:text-foreground"><ArrowLeft className="w-4 h-4" /> Back</button>
          <h2 className="text-xl font-semibold">Confirm Purchase</h2>

          {/* Payment Timer */}
          <div className="p-4 bg-amber-500/10 border border-amber-500/30 rounded-xl">
            <CountdownTimer 
              seconds={PAYMENT_TIMEOUT_SECONDS} 
              onExpire={() => {
                toast.error("Payment session expired. Please try again.");
                setStep(2);
                setValidationResult(null);
              }}
              label="Complete payment within"
            />
          </div>

          {/* Validation Success Badge */}
          {validationResult?.valid && (
            <div className="bg-emerald-500/10 border border-emerald-500/30 rounded-xl p-4 flex items-center gap-3">
              <div className="w-10 h-10 bg-emerald-500/20 rounded-full flex items-center justify-center">
                <Check className="w-5 h-5 text-emerald-500" />
              </div>
              <div>
                <p className="font-medium text-emerald-400">Account Verified</p>
                {validationResult.data?.customer_name && (
                  <p className="text-sm text-muted-foreground">{validationResult.data.customer_name}</p>
                )}
              </div>
            </div>
          )}

          <div className="bg-card border border-border/50 rounded-2xl p-6 space-y-4">
            <div className="flex justify-between items-center pb-4 border-b border-border/50">
              <span className="text-muted-foreground">Provider</span>
              <span className="font-medium">{selectedProvider.code}</span>
            </div>
            <div className="flex justify-between items-center pb-4 border-b border-border/50">
              <span className="text-muted-foreground">{selectedProvider.account_label || "Meter Number"}</span>
              <span className="font-mono">{formData.account_number}</span>
            </div>
            {formData.package && (
              <div className="flex justify-between items-center pb-4 border-b border-border/50">
                <span className="text-muted-foreground">Package</span>
                <span className="text-blue-400">{formData.package.name}</span>
              </div>
            )}
            {formData.location && (
              <div className="flex justify-between items-center pb-4 border-b border-border/50">
                <span className="text-muted-foreground">Location</span>
                <span>{formData.location.name}</span>
              </div>
            )}
            <div className="flex justify-between items-center">
              <span className="text-muted-foreground">Amount</span>
              <span className="text-2xl font-bold text-primary">MWK {parseFloat(formData.amount).toLocaleString()}</span>
            </div>
          </div>

          <button onClick={handleConfirmPayment} disabled={processing} className="w-full py-4 bg-primary text-white rounded-xl font-semibold hover:bg-primary/90 transition-all disabled:opacity-50 flex items-center justify-center gap-2" data-testid="confirm-payment-btn">
            {processing ? <><Loader2 className="w-5 h-5 animate-spin" />Processing...</> : <><CreditCard className="w-5 h-5" />Pay Now</>}
          </button>
        </div>
      )}

      {/* Step 4: Success */}
      {step === 4 && transaction && (
        <div className="text-center space-y-6">
          <div className="w-20 h-20 bg-emerald-500/20 rounded-full flex items-center justify-center mx-auto"><Check className="w-10 h-10 text-emerald-500" /></div>
          <div>
            <h2 className="text-2xl font-bold mb-2">Payment Successful!</h2>
            <p className="text-muted-foreground">{selectedProvider?.type === "tv" ? "Your subscription has been renewed" : "Your token has been generated"}</p>
          </div>

          <div className="token-card rounded-2xl p-6 space-y-4">
            <div className="text-center">
              <p className="text-sm text-muted-foreground mb-2">{selectedProvider?.type === "tv" ? "Confirmation Code" : "Your Token"}</p>
              <p className="token-value" data-testid="token-value">{transaction.token}</p>
            </div>
            {transaction.token_units && (
              <div className="flex justify-between text-sm">
                <span className="text-muted-foreground">{selectedProvider?.type === "tv" ? "Days" : "Units"}</span>
                <span className="font-medium">{transaction.token_units}</span>
              </div>
            )}
            <div className="flex justify-between text-sm">
              <span className="text-muted-foreground">Reference</span>
              <span className="font-mono text-xs">{transaction.reference}</span>
            </div>
          </div>

          <button onClick={() => { navigator.clipboard.writeText(transaction.token); toast.success("Token copied!"); }} className="w-full py-3 bg-muted rounded-xl font-medium hover:bg-muted/80 transition-all flex items-center justify-center gap-2" data-testid="copy-token-btn">
            <Copy className="w-4 h-4" /> Copy Token
          </button>

          <button onClick={() => navigate("/")} className="text-primary hover:underline">Back to Dashboard</button>
        </div>
      )}
    </motion.div>
  );
};

// ===================== TRANSACTION ITEM =====================
const TransactionItem = ({ transaction, compact = false, showDownload = false }) => {
  const [downloading, setDownloading] = useState(false);
  const statusColors = { pending: "status-pending", success: "status-success", failed: "status-failed" };

  const getIcon = () => {
    if (transaction.provider_code === "ESCOM") return <Zap className="w-5 h-5 text-yellow-500" />;
    if (["DSTV", "GOTV"].includes(transaction.provider_code)) return <Tv className="w-5 h-5 text-blue-500" />;
    return <Droplets className="w-5 h-5 text-cyan-500" />;
  };

  const getIconBg = () => {
    if (transaction.provider_code === "ESCOM") return "bg-yellow-500/20";
    if (["DSTV", "GOTV"].includes(transaction.provider_code)) return "bg-blue-500/20";
    return "bg-cyan-500/20";
  };

  const handleDownloadReceipt = async () => {
    setDownloading(true);
    try {
      const response = await api.get(`/transactions/${transaction.id}/receipt`, { responseType: 'blob' });
      const url = window.URL.createObjectURL(new Blob([response.data]));
      const link = document.createElement('a');
      link.href = url;
      link.setAttribute('download', `receipt_${transaction.reference}.pdf`);
      document.body.appendChild(link);
      link.click();
      link.remove();
      window.URL.revokeObjectURL(url);
      toast.success("Receipt downloaded!");
    } catch (error) {
      toast.error("Failed to download receipt");
    } finally {
      setDownloading(false);
    }
  };

  return (
    <div className={`flex items-center gap-4 ${compact ? "py-3" : "p-4 bg-card border border-border/50 rounded-xl"}`}>
      <div className={`w-10 h-10 rounded-xl flex items-center justify-center ${getIconBg()}`}>{getIcon()}</div>
      <div className="flex-1 min-w-0">
        <p className="font-medium truncate">{transaction.provider_code}</p>
        <p className="text-sm text-muted-foreground truncate">{transaction.account_number}</p>
      </div>
      <div className="text-right">
        <p className="font-semibold">MWK {transaction.amount.toLocaleString()}</p>
        <span className={`inline-block px-2 py-0.5 text-xs rounded-full ${statusColors[transaction.status]}`}>{transaction.status}</span>
      </div>
      {transaction.token && (
        <button onClick={() => { navigator.clipboard.writeText(transaction.token); toast.success("Token copied!"); }} className="p-2 hover:bg-muted rounded-lg transition-all" title="Copy token">
          <Copy className="w-4 h-4" />
        </button>
      )}
      {(showDownload || !compact) && transaction.status === "success" && (
        <button onClick={handleDownloadReceipt} disabled={downloading} className="p-2 hover:bg-muted rounded-lg transition-all" title="Download receipt" data-testid={`download-receipt-${transaction.id}`}>
          {downloading ? <Loader2 className="w-4 h-4 animate-spin" /> : <Download className="w-4 h-4" />}
        </button>
      )}
    </div>
  );
};

// ===================== HISTORY PAGE =====================
const HistoryPage = () => {
  const [transactions, setTransactions] = useState([]);
  const [loading, setLoading] = useState(true);

  useEffect(() => { fetchTransactions(); }, []);

  const fetchTransactions = async () => {
    try {
      const response = await api.get("/transactions");
      setTransactions(response.data);
    } catch (error) {
      toast.error("Failed to load transactions");
    } finally {
      setLoading(false);
    }
  };

  if (loading) return <div className="space-y-4"><div className="h-8 w-48 loading-shimmer rounded" />{[1, 2, 3].map((i) => <div key={i} className="h-20 loading-shimmer rounded-xl" />)}</div>;

  return (
    <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="space-y-6">
      <h1 className="text-2xl font-bold">Transaction History</h1>
      {transactions.length > 0 ? (
        <div className="space-y-3">{transactions.map((tx) => <TransactionItem key={tx.id} transaction={tx} />)}</div>
      ) : (
        <div className="text-center py-12"><History className="w-16 h-16 mx-auto mb-4 text-muted-foreground/50" /><p className="text-muted-foreground">No transactions yet</p></div>
      )}
    </motion.div>
  );
};

// ===================== METER MONITORING DASHBOARD =====================
const MeterDashboard = () => {
  const [meters, setMeters] = useState([]);
  const [selectedMeter, setSelectedMeter] = useState(null);
  const [meterData, setMeterData] = useState(null);
  const [loading, setLoading] = useState(true);
  const [detailLoading, setDetailLoading] = useState(false);
  const navigate = useNavigate();

  useEffect(() => { fetchMeters(); }, []);

  const fetchMeters = async () => {
    try {
      const response = await api.get("/meters/list");
      setMeters(response.data.meters || []);
      if (response.data.meters?.length > 0) {
        loadMeterDetails(response.data.meters[0]);
      }
    } catch (error) {
      console.error("Failed to load meters:", error);
    } finally {
      setLoading(false);
    }
  };

  const loadMeterDetails = async (meter) => {
    setSelectedMeter(meter);
    setDetailLoading(true);
    try {
      const response = await api.get(`/meters/dashboard/${meter.account_number}`);
      setMeterData(response.data);
    } catch (error) {
      toast.error("Failed to load meter details");
    } finally {
      setDetailLoading(false);
    }
  };

  const getProviderIcon = (code) => {
    if (code === "ESCOM") return <Zap className="w-5 h-5 text-yellow-500" />;
    return <Droplets className="w-5 h-5 text-cyan-500" />;
  };

  const getProviderColor = (code) => {
    if (code === "ESCOM") return "bg-yellow-500/20";
    return "bg-cyan-500/20";
  };

  if (loading) {
    return (
      <div className="space-y-6">
        <div className="h-8 w-48 loading-shimmer rounded" />
        <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
          {[1, 2, 3].map(i => <div key={i} className="h-32 loading-shimmer rounded-xl" />)}
        </div>
      </div>
    );
  }

  if (meters.length === 0) {
    return (
      <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="space-y-6">
        <h1 className="text-2xl font-bold flex items-center gap-2">
          <Gauge className="w-6 h-6 text-primary" /> Meter Monitor
        </h1>
        <div className="text-center py-16 bg-card border border-border/50 rounded-2xl">
          <Gauge className="w-16 h-16 mx-auto mb-4 text-muted-foreground/50" />
          <h3 className="text-lg font-semibold mb-2">No Meters Found</h3>
          <p className="text-muted-foreground mb-4">Start purchasing electricity or water tokens to track your usage</p>
          <button onClick={() => navigate("/buy")} className="px-6 py-3 bg-primary text-white rounded-xl font-medium hover:bg-primary/90 transition-all">
            Buy Tokens
          </button>
        </div>
      </motion.div>
    );
  }

  return (
    <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-bold flex items-center gap-2">
            <Gauge className="w-6 h-6 text-primary" /> Meter Monitor
          </h1>
          <p className="text-muted-foreground">Track your utility consumption and costs</p>
        </div>
      </div>

      {/* Meter Selector */}
      <div className="flex flex-wrap gap-3">
        {meters.map((meter) => (
          <button key={meter.account_number} onClick={() => loadMeterDetails(meter)}
            className={`flex items-center gap-3 px-4 py-3 rounded-xl border transition-all ${
              selectedMeter?.account_number === meter.account_number
                ? "bg-primary/10 border-primary text-primary"
                : "bg-card border-border hover:border-primary/50"
            }`} data-testid={`meter-select-${meter.account_number}`}>
            <div className={`w-10 h-10 rounded-lg flex items-center justify-center ${getProviderColor(meter.provider_code)}`}>
              {getProviderIcon(meter.provider_code)}
            </div>
            <div className="text-left">
              <p className="font-medium">{meter.nickname || meter.account_number}</p>
              <p className="text-xs text-muted-foreground">{meter.provider_code}</p>
            </div>
          </button>
        ))}
      </div>

      {detailLoading ? (
        <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
          {[1, 2, 3].map(i => <div key={i} className="h-32 loading-shimmer rounded-xl" />)}
        </div>
      ) : meterData ? (
        <>
          {/* Summary Cards */}
          <div className="grid grid-cols-1 md:grid-cols-4 gap-4">
            <div className="bg-card border border-border/50 rounded-xl p-6">
              <div className="flex items-center gap-4">
                <div className={`w-12 h-12 rounded-xl flex items-center justify-center ${getProviderColor(meterData.meter.provider_code)}`}>
                  {getProviderIcon(meterData.meter.provider_code)}
                </div>
                <div>
                  <p className="text-muted-foreground text-sm">Total Spent</p>
                  <p className="text-2xl font-bold">MWK {meterData.summary.total_spent.toLocaleString()}</p>
                </div>
              </div>
            </div>

            <div className="bg-card border border-border/50 rounded-xl p-6">
              <div className="flex items-center gap-4">
                <div className="w-12 h-12 bg-emerald-500/20 rounded-xl flex items-center justify-center">
                  <Activity className="w-6 h-6 text-emerald-500" />
                </div>
                <div>
                  <p className="text-muted-foreground text-sm">Total Units</p>
                  <p className="text-2xl font-bold">{meterData.summary.total_units.toLocaleString()} {meterData.summary.unit_label}</p>
                </div>
              </div>
            </div>

            <div className="bg-card border border-border/50 rounded-xl p-6">
              <div className="flex items-center gap-4">
                <div className="w-12 h-12 bg-blue-500/20 rounded-xl flex items-center justify-center">
                  <BarChart3 className="w-6 h-6 text-blue-500" />
                </div>
                <div>
                  <p className="text-muted-foreground text-sm">Avg Purchase</p>
                  <p className="text-2xl font-bold">MWK {meterData.summary.average_purchase.toLocaleString()}</p>
                </div>
              </div>
            </div>

            <div className="bg-card border border-border/50 rounded-xl p-6">
              <div className="flex items-center gap-4">
                <div className={`w-12 h-12 rounded-xl flex items-center justify-center ${
                  meterData.trend.direction === "up" ? "bg-red-500/20" : 
                  meterData.trend.direction === "down" ? "bg-emerald-500/20" : "bg-gray-500/20"
                }`}>
                  {meterData.trend.direction === "up" ? (
                    <ArrowUpRight className="w-6 h-6 text-red-500" />
                  ) : meterData.trend.direction === "down" ? (
                    <ArrowDownRight className="w-6 h-6 text-emerald-500" />
                  ) : (
                    <TrendingUp className="w-6 h-6 text-gray-500" />
                  )}
                </div>
                <div>
                  <p className="text-muted-foreground text-sm">Trend</p>
                  <p className={`text-2xl font-bold ${
                    meterData.trend.direction === "up" ? "text-red-500" : 
                    meterData.trend.direction === "down" ? "text-emerald-500" : ""
                  }`}>
                    {meterData.trend.percentage > 0 ? "+" : ""}{meterData.trend.percentage}%
                  </p>
                </div>
              </div>
            </div>
          </div>

          {/* Main Content Grid */}
          <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
            {/* Monthly Usage Chart */}
            <div className="lg:col-span-2 bg-card border border-border/50 rounded-xl p-6">
              <h3 className="font-semibold mb-4 flex items-center gap-2">
                <Calendar className="w-5 h-5 text-primary" /> Monthly History
              </h3>
              {meterData.monthly_history.length > 0 ? (
                <div className="space-y-3">
                  {meterData.monthly_history.map((month, idx) => {
                    const maxAmount = Math.max(...meterData.monthly_history.map(m => m.amount));
                    const percentage = (month.amount / maxAmount) * 100;
                    return (
                      <div key={idx} className="space-y-1">
                        <div className="flex justify-between text-sm">
                          <span className="text-muted-foreground">{month.month}</span>
                          <span className="font-medium">MWK {month.amount.toLocaleString()}</span>
                        </div>
                        <div className="h-3 bg-muted rounded-full overflow-hidden">
                          <motion.div initial={{ width: 0 }} animate={{ width: `${percentage}%` }} transition={{ delay: idx * 0.05 }}
                            className={`h-full rounded-full ${
                              meterData.meter.provider_code === "ESCOM" ? "bg-yellow-500" : "bg-cyan-500"
                            }`} />
                        </div>
                        <div className="flex justify-between text-xs text-muted-foreground">
                          <span>{month.units.toFixed(1)} {meterData.summary.unit_label}</span>
                          <span>{month.purchases} purchase{month.purchases !== 1 ? "s" : ""}</span>
                        </div>
                      </div>
                    );
                  })}
                </div>
              ) : (
                <p className="text-muted-foreground text-center py-8">No history data available</p>
              )}
            </div>

            {/* Postpaid Comparison */}
            <div className="space-y-6">
              <div className="bg-gradient-to-br from-primary/20 to-purple-500/20 border border-primary/30 rounded-xl p-6">
                <h3 className="font-semibold mb-4 flex items-center gap-2">
                  <PieChart className="w-5 h-5 text-primary" /> Postpaid vs Prepaid
                </h3>
                <div className="space-y-4">
                  <div>
                    <p className="text-sm text-muted-foreground">If you were on postpaid</p>
                    <p className="text-2xl font-bold text-orange-400">MWK {meterData.postpaid_comparison.estimated_monthly_bill.toLocaleString()}/mo</p>
                  </div>
                  <div>
                    <p className="text-sm text-muted-foreground">Your prepaid average</p>
                    <p className="text-2xl font-bold text-emerald-400">MWK {meterData.postpaid_comparison.prepaid_monthly_avg.toLocaleString()}/mo</p>
                  </div>
                  {meterData.postpaid_comparison.savings_with_prepaid > 0 && (
                    <div className="pt-4 border-t border-primary/30">
                      <p className="text-sm text-emerald-400 flex items-center gap-1">
                        <Check className="w-4 h-4" /> You save approximately
                      </p>
                      <p className="text-xl font-bold text-emerald-400">
                        MWK {meterData.postpaid_comparison.savings_with_prepaid.toLocaleString()}/month
                      </p>
                    </div>
                  )}
                </div>
                <p className="mt-4 text-xs text-muted-foreground">
                  <Info className="w-3 h-3 inline mr-1" />
                  {meterData.postpaid_comparison.note}
                </p>
              </div>

              {/* Rate Tiers */}
              <div className="bg-card border border-border/50 rounded-xl p-6">
                <h3 className="font-semibold mb-4 flex items-center gap-2">
                  <BarChart3 className="w-5 h-5 text-blue-500" /> Rate Tiers
                </h3>
                <div className="space-y-2">
                  {meterData.rates.tiers.map((tier, idx) => (
                    <div key={idx} className="flex justify-between text-sm py-2 border-b border-border/30 last:border-0">
                      <span className="text-muted-foreground">{tier.label}</span>
                      <span className="font-medium">MWK {tier.rate}/{meterData.summary.unit_label}</span>
                    </div>
                  ))}
                  <div className="flex justify-between text-sm pt-2">
                    <span className="text-muted-foreground">Fixed Charge (Postpaid)</span>
                    <span className="font-medium">MWK {meterData.rates.fixed_charge.toLocaleString()}</span>
                  </div>
                </div>
              </div>
            </div>
          </div>

          {/* Tips Section */}
          <div className="bg-card border border-border/50 rounded-xl p-6">
            <h3 className="font-semibold mb-4 flex items-center gap-2">
              <Lightbulb className="w-5 h-5 text-yellow-500" /> Energy Saving Tips
            </h3>
            <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
              {meterData.tips.map((tip, idx) => (
                <div key={idx} className="flex items-start gap-3 p-3 bg-muted/30 rounded-lg">
                  <div className="w-6 h-6 bg-yellow-500/20 rounded-full flex items-center justify-center flex-shrink-0 mt-0.5">
                    <span className="text-xs font-bold text-yellow-500">{idx + 1}</span>
                  </div>
                  <p className="text-sm">{tip}</p>
                </div>
              ))}
            </div>
          </div>

          {/* Recent Transactions */}
          <div className="bg-card border border-border/50 rounded-xl p-6">
            <div className="flex items-center justify-between mb-4">
              <h3 className="font-semibold">Recent Purchases</h3>
              <button onClick={() => navigate("/history")} className="text-sm text-primary hover:underline">View All</button>
            </div>
            <div className="space-y-3">
              {meterData.recent_transactions.map((tx) => (
                <TransactionItem key={tx.id} transaction={tx} compact />
              ))}
            </div>
          </div>
        </>
      ) : (
        <div className="text-center py-12">
          <AlertTriangle className="w-12 h-12 mx-auto mb-4 text-muted-foreground/50" />
          <p className="text-muted-foreground">Select a meter to view details</p>
        </div>
      )}
    </motion.div>
  );
};

// ===================== TV SUBSCRIPTION DASHBOARD =====================
const SubscriptionDashboard = () => {
  const [data, setData] = useState(null);
  const [loading, setLoading] = useState(true);
  const [selectedAccount, setSelectedAccount] = useState(null);
  const [accountHistory, setAccountHistory] = useState(null);
  const [historyLoading, setHistoryLoading] = useState(false);
  const navigate = useNavigate();

  useEffect(() => { fetchSubscriptions(); }, []);

  const fetchSubscriptions = async () => {
    try {
      const response = await api.get("/subscriptions/dashboard");
      setData(response.data);
      if (response.data.subscriptions?.length > 0) {
        loadAccountHistory(response.data.subscriptions[0]);
      }
    } catch (error) {
      console.error("Failed to load subscriptions:", error);
    } finally {
      setLoading(false);
    }
  };

  const loadAccountHistory = async (subscription) => {
    setSelectedAccount(subscription);
    setHistoryLoading(true);
    try {
      const response = await api.get(`/subscriptions/${subscription.account_number}/history`);
      setAccountHistory(response.data);
    } catch (error) {
      toast.error("Failed to load subscription history");
    } finally {
      setHistoryLoading(false);
    }
  };

  const getStatusColor = (status) => {
    if (status === "active") return "bg-emerald-500/20 text-emerald-500";
    if (status === "expiring_soon") return "bg-orange-500/20 text-orange-500";
    return "bg-red-500/20 text-red-500";
  };

  const getStatusIcon = (status) => {
    if (status === "active") return <Check className="w-4 h-4" />;
    if (status === "expiring_soon") return <Clock className="w-4 h-4" />;
    return <AlertTriangle className="w-4 h-4" />;
  };

  if (loading) {
    return (
      <div className="space-y-6">
        <div className="h-8 w-48 loading-shimmer rounded" />
        <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
          {[1, 2, 3].map(i => <div key={i} className="h-32 loading-shimmer rounded-xl" />)}
        </div>
      </div>
    );
  }

  if (!data || data.subscriptions.length === 0) {
    return (
      <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="space-y-6">
        <h1 className="text-2xl font-bold flex items-center gap-2">
          <Tv className="w-6 h-6 text-blue-500" /> TV Subscriptions
        </h1>
        <div className="text-center py-16 bg-card border border-border/50 rounded-2xl">
          <Tv className="w-16 h-16 mx-auto mb-4 text-muted-foreground/50" />
          <h3 className="text-lg font-semibold mb-2">No Subscriptions Found</h3>
          <p className="text-muted-foreground mb-4">Start purchasing DStv or GOtv subscriptions to track them here</p>
          <button onClick={() => navigate("/buy?provider=DSTV")} className="px-6 py-3 bg-blue-600 text-white rounded-xl font-medium hover:bg-blue-700 transition-all">
            Buy DStv Package
          </button>
        </div>
      </motion.div>
    );
  }

  return (
    <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="space-y-6">
      <div className="flex items-center justify-between">
        <div>
          <h1 className="text-2xl font-bold flex items-center gap-2">
            <Tv className="w-6 h-6 text-blue-500" /> TV Subscriptions
          </h1>
          <p className="text-muted-foreground">Monitor your DStv and GOtv subscriptions</p>
        </div>
      </div>

      {/* Expiring Soon Alert */}
      {data.expiring_soon?.length > 0 && (
        <div className="bg-orange-500/10 border border-orange-500/30 rounded-xl p-4" data-testid="expiring-subscriptions-alert">
          <div className="flex items-start gap-3">
            <div className="w-10 h-10 bg-orange-500/20 rounded-lg flex items-center justify-center flex-shrink-0">
              <BellRing className="w-5 h-5 text-orange-500" />
            </div>
            <div className="flex-1">
              <h3 className="font-semibold text-orange-500">Subscriptions Expiring Soon</h3>
              <div className="mt-2 space-y-2">
                {data.expiring_soon.map((sub, idx) => (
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

      {/* Summary Cards */}
      <div className="grid grid-cols-1 md:grid-cols-4 gap-4">
        <div className="bg-card border border-border/50 rounded-xl p-6">
          <div className="flex items-center gap-4">
            <div className="w-12 h-12 bg-blue-500/20 rounded-xl flex items-center justify-center">
              <Tv className="w-6 h-6 text-blue-500" />
            </div>
            <div>
              <p className="text-muted-foreground text-sm">Total Spent</p>
              <p className="text-2xl font-bold">MWK {data.total_spent.toLocaleString()}</p>
            </div>
          </div>
        </div>

        <div className="bg-card border border-border/50 rounded-xl p-6">
          <div className="flex items-center gap-4">
            <div className="w-12 h-12 bg-emerald-500/20 rounded-xl flex items-center justify-center">
              <Check className="w-6 h-6 text-emerald-500" />
            </div>
            <div>
              <p className="text-muted-foreground text-sm">Active</p>
              <p className="text-2xl font-bold">{data.active_count}</p>
            </div>
          </div>
        </div>

        <div className="bg-card border border-border/50 rounded-xl p-6">
          <div className="flex items-center gap-4">
            <div className="w-12 h-12 bg-purple-500/20 rounded-xl flex items-center justify-center">
              <Monitor className="w-6 h-6 text-purple-500" />
            </div>
            <div>
              <p className="text-muted-foreground text-sm">DStv</p>
              <p className="text-2xl font-bold">{data.provider_breakdown?.DSTV || 0}</p>
            </div>
          </div>
        </div>

        <div className="bg-card border border-border/50 rounded-xl p-6">
          <div className="flex items-center gap-4">
            <div className="w-12 h-12 bg-green-500/20 rounded-xl flex items-center justify-center">
              <Tv className="w-6 h-6 text-green-500" />
            </div>
            <div>
              <p className="text-muted-foreground text-sm">GOtv</p>
              <p className="text-2xl font-bold">{data.provider_breakdown?.GOTV || 0}</p>
            </div>
          </div>
        </div>
      </div>

      {/* Subscription Selector */}
      <div className="flex flex-wrap gap-3">
        {data.subscriptions.map((sub) => (
          <button key={`${sub.provider_code}_${sub.account_number}`} onClick={() => loadAccountHistory(sub)}
            className={`flex items-center gap-3 px-4 py-3 rounded-xl border transition-all ${
              selectedAccount?.account_number === sub.account_number
                ? "bg-blue-500/10 border-blue-500 text-blue-400"
                : "bg-card border-border hover:border-blue-500/50"
            }`} data-testid={`sub-select-${sub.account_number}`}>
            <div className={`w-10 h-10 rounded-lg flex items-center justify-center ${sub.provider_code === "DSTV" ? "bg-purple-500/20" : "bg-green-500/20"}`}>
              <Tv className={`w-5 h-5 ${sub.provider_code === "DSTV" ? "text-purple-500" : "text-green-500"}`} />
            </div>
            <div className="text-left">
              <p className="font-medium">{sub.nickname || sub.account_number}</p>
              <div className="flex items-center gap-2">
                <span className="text-xs text-muted-foreground">{sub.provider_code}</span>
                <span className={`text-xs px-1.5 py-0.5 rounded ${getStatusColor(sub.status)}`}>
                  {sub.status === "active" ? `${sub.days_left}d left` : sub.status === "expiring_soon" ? `${sub.days_left}d left` : "Expired"}
                </span>
              </div>
            </div>
          </button>
        ))}
      </div>

      {/* Subscription Details */}
      {historyLoading ? (
        <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
          {[1, 2, 3].map(i => <div key={i} className="h-64 loading-shimmer rounded-xl" />)}
        </div>
      ) : accountHistory ? (
        <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
          {/* Current Status */}
          <div className="bg-card border border-border/50 rounded-xl p-6">
            <h3 className="font-semibold mb-4 flex items-center gap-2">
              <Activity className="w-5 h-5 text-blue-500" /> Current Status
            </h3>
            <div className="space-y-4">
              <div className={`p-4 rounded-lg ${getStatusColor(accountHistory.stats.current_status)}`}>
                <div className="flex items-center gap-2 mb-2">
                  {getStatusIcon(accountHistory.stats.current_status)}
                  <span className="font-semibold capitalize">{accountHistory.stats.current_status.replace("_", " ")}</span>
                </div>
                {accountHistory.stats.days_left > 0 && (
                  <p className="text-sm">{accountHistory.stats.days_left} days remaining</p>
                )}
              </div>
              
              {accountHistory.stats.current_package && (
                <div>
                  <p className="text-sm text-muted-foreground">Current Package</p>
                  <p className="font-semibold">{accountHistory.stats.current_package}</p>
                </div>
              )}
              
              {accountHistory.stats.expires_at && (
                <div>
                  <p className="text-sm text-muted-foreground">Expires On</p>
                  <p className="font-medium">{new Date(accountHistory.stats.expires_at).toLocaleDateString("en-GB", { day: "numeric", month: "long", year: "numeric" })}</p>
                </div>
              )}
              
              <button onClick={() => navigate(`/buy?provider=${accountHistory.provider_code}`)} 
                className="w-full py-3 bg-blue-600 text-white rounded-lg font-medium hover:bg-blue-700 transition-all mt-4">
                Renew Subscription
              </button>
            </div>
          </div>

          {/* Statistics */}
          <div className="bg-card border border-border/50 rounded-xl p-6">
            <h3 className="font-semibold mb-4 flex items-center gap-2">
              <BarChart3 className="w-5 h-5 text-purple-500" /> Statistics
            </h3>
            <div className="space-y-4">
              <div className="flex justify-between items-center py-2 border-b border-border/30">
                <span className="text-muted-foreground">Total Spent</span>
                <span className="font-bold text-lg">MWK {accountHistory.stats.total_spent.toLocaleString()}</span>
              </div>
              <div className="flex justify-between items-center py-2 border-b border-border/30">
                <span className="text-muted-foreground">Total Renewals</span>
                <span className="font-semibold">{accountHistory.stats.total_renewals}</span>
              </div>
              <div className="flex justify-between items-center py-2 border-b border-border/30">
                <span className="text-muted-foreground">Most Used Package</span>
                <span className="font-semibold text-blue-400">{accountHistory.stats.most_used_package || "N/A"}</span>
              </div>
              <div className="flex justify-between items-center py-2">
                <span className="text-muted-foreground">Avg Renewal</span>
                <span className="font-semibold">{accountHistory.stats.avg_renewal_days} days</span>
              </div>
              
              {accountHistory.renewal_recommendation && (
                <div className="mt-4 p-3 bg-blue-500/10 border border-blue-500/30 rounded-lg">
                  <p className="text-sm text-blue-400 flex items-center gap-2">
                    <Lightbulb className="w-4 h-4" />
                    {accountHistory.renewal_recommendation}
                  </p>
                </div>
              )}
            </div>
          </div>

          {/* Package Distribution */}
          <div className="bg-card border border-border/50 rounded-xl p-6">
            <h3 className="font-semibold mb-4 flex items-center gap-2">
              <PieChart className="w-5 h-5 text-emerald-500" /> Package History
            </h3>
            <div className="space-y-3">
              {Object.entries(accountHistory.stats.package_distribution || {}).map(([pkg, count], idx) => {
                const total = Object.values(accountHistory.stats.package_distribution).reduce((a, b) => a + b, 0);
                const percentage = (count / total) * 100;
                return (
                  <div key={idx} className="space-y-1">
                    <div className="flex justify-between text-sm">
                      <span>{pkg}</span>
                      <span className="text-muted-foreground">{count} time{count !== 1 ? "s" : ""}</span>
                    </div>
                    <div className="h-2 bg-muted rounded-full overflow-hidden">
                      <motion.div initial={{ width: 0 }} animate={{ width: `${percentage}%` }} transition={{ delay: idx * 0.1 }}
                        className="h-full bg-blue-500 rounded-full" />
                    </div>
                  </div>
                );
              })}
            </div>

            {/* Available Packages */}
            <h4 className="font-medium mt-6 mb-3 text-sm text-muted-foreground">Available Packages</h4>
            <div className="space-y-2 max-h-40 overflow-y-auto">
              {accountHistory.packages_available?.map((pkg, idx) => (
                <div key={idx} className="flex justify-between text-sm py-1.5 border-b border-border/20 last:border-0">
                  <span>{pkg.name}</span>
                  <span className="font-medium">MWK {pkg.price.toLocaleString()}</span>
                </div>
              ))}
            </div>
          </div>
        </div>
      ) : null}

      {/* Recent Transactions */}
      {accountHistory && (
        <div className="bg-card border border-border/50 rounded-xl p-6">
          <div className="flex items-center justify-between mb-4">
            <h3 className="font-semibold">Recent Renewals</h3>
            <button onClick={() => navigate("/history")} className="text-sm text-primary hover:underline">View All</button>
          </div>
          <div className="space-y-3">
            {accountHistory.transactions?.slice(0, 5).map((tx) => (
              <TransactionItem key={tx.id} transaction={tx} showDownload />
            ))}
          </div>
        </div>
      )}
    </motion.div>
  );
};

// ===================== REAL-TIME MONITORING DASHBOARD =====================
const RealTimeMonitoringDashboard = () => {
  const [dashboard, setDashboard] = useState(null);
  const [loading, setLoading] = useState(true);
  const [selectedMeter, setSelectedMeter] = useState(null);
  const [meterHistory, setMeterHistory] = useState(null);
  const [historyPeriod, setHistoryPeriod] = useState("week");
  const [showAddAlert, setShowAddAlert] = useState(false);
  const [alertForm, setAlertForm] = useState({ alert_type: "low_balance", threshold: 50 });

  useEffect(() => { fetchDashboard(); }, []);

  const fetchDashboard = async () => {
    try {
      const response = await api.get("/monitoring/dashboard");
      setDashboard(response.data);
      if (response.data.meters?.length > 0) {
        setSelectedMeter(response.data.meters[0]);
        fetchMeterHistory(response.data.meters[0]);
      }
    } catch (error) {
      console.error("Failed to load monitoring dashboard:", error);
    } finally {
      setLoading(false);
    }
  };

  const fetchMeterHistory = async (meter) => {
    try {
      const response = await api.get(`/monitoring/meters/${meter.meter_number}/history?provider_code=${meter.provider_code}&period=${historyPeriod}`);
      setMeterHistory(response.data);
    } catch (error) {
      console.error("Failed to load meter history:", error);
    }
  };

  const createAlert = async () => {
    try {
      await api.post("/monitoring/alerts", {
        meter_number: selectedMeter.meter_number,
        ...alertForm
      });
      toast.success("Alert created successfully");
      setShowAddAlert(false);
      fetchDashboard();
    } catch (error) {
      toast.error("Failed to create alert");
    }
  };

  if (loading) {
    return (
      <div className="flex items-center justify-center py-20">
        <Loader2 className="w-8 h-8 animate-spin text-emerald-500" />
      </div>
    );
  }

  return (
    <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} className="space-y-6" data-testid="monitoring-dashboard">
      {/* Header */}
      <div className="flex justify-between items-center">
        <div>
          <h1 className="text-2xl font-bold">Real-Time Monitoring</h1>
          <p className="text-muted-foreground">Track your electricity and water usage in real-time</p>
        </div>
      </div>

      {/* Summary Cards */}
      <div className="grid grid-cols-1 md:grid-cols-4 gap-4">
        <div className="bg-card border border-border/50 rounded-xl p-4">
          <div className="flex items-center gap-3">
            <div className="p-2 rounded-lg bg-emerald-500/10">
              <Gauge className="w-5 h-5 text-emerald-500" />
            </div>
            <div>
              <p className="text-sm text-muted-foreground">Total Meters</p>
              <p className="text-xl font-bold">{dashboard?.summary?.total_meters || 0}</p>
            </div>
          </div>
        </div>
        <div className="bg-card border border-border/50 rounded-xl p-4">
          <div className="flex items-center gap-3">
            <div className="p-2 rounded-lg bg-blue-500/10">
              <Wallet className="w-5 h-5 text-blue-500" />
            </div>
            <div>
              <p className="text-sm text-muted-foreground">Total Balance</p>
              <p className="text-xl font-bold">MWK {(dashboard?.summary?.total_balance || 0).toLocaleString()}</p>
            </div>
          </div>
        </div>
        <div className="bg-card border border-border/50 rounded-xl p-4">
          <div className="flex items-center gap-3">
            <div className="p-2 rounded-lg bg-orange-500/10">
              <AlertTriangle className="w-5 h-5 text-orange-500" />
            </div>
            <div>
              <p className="text-sm text-muted-foreground">Low Balance</p>
              <p className="text-xl font-bold">{dashboard?.summary?.low_balance_count || 0}</p>
            </div>
          </div>
        </div>
        <div className="bg-card border border-border/50 rounded-xl p-4">
          <div className="flex items-center gap-3">
            <div className="p-2 rounded-lg bg-purple-500/10">
              <Bell className="w-5 h-5 text-purple-500" />
            </div>
            <div>
              <p className="text-sm text-muted-foreground">Active Alerts</p>
              <p className="text-xl font-bold">{dashboard?.alerts?.length || 0}</p>
            </div>
          </div>
        </div>
      </div>

      {/* Main Content */}
      <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
        {/* Meter List */}
        <div className="bg-card border border-border/50 rounded-xl p-4">
          <h2 className="font-semibold mb-4">Your Meters</h2>
          <div className="space-y-3">
            {dashboard?.meters?.length === 0 ? (
              <p className="text-muted-foreground text-sm">No meters being monitored. Add meters from your transaction history.</p>
            ) : (
              dashboard?.meters?.map((meter) => (
                <div key={`${meter.meter_number}_${meter.provider_code}`}
                  onClick={() => { setSelectedMeter(meter); fetchMeterHistory(meter); }}
                  className={`p-3 rounded-lg border cursor-pointer transition-all ${selectedMeter?.meter_number === meter.meter_number ? "border-emerald-500 bg-emerald-500/10" : "border-border/50 hover:bg-muted/50"}`}>
                  <div className="flex items-center gap-3">
                    <div className={`p-2 rounded-lg ${meter.provider_code.toLowerCase().includes("escom") ? "bg-yellow-500/10" : "bg-blue-500/10"}`}>
                      {meter.provider_code.toLowerCase().includes("escom") ? <Zap className="w-4 h-4 text-yellow-500" /> : <Droplets className="w-4 h-4 text-blue-500" />}
                    </div>
                    <div className="flex-1">
                      <p className="font-medium text-sm">{meter.meter_number}</p>
                      <p className="text-xs text-muted-foreground">{meter.provider_code}</p>
                    </div>
                    {(meter.balance_units || 0) < 50 && (
                      <AlertTriangle className="w-4 h-4 text-orange-500" />
                    )}
                  </div>
                  <div className="mt-2 grid grid-cols-2 gap-2 text-xs">
                    <div>
                      <p className="text-muted-foreground">Balance</p>
                      <p className="font-medium">{meter.balance_units?.toFixed(1) || "N/A"} units</p>
                    </div>
                    <div>
                      <p className="text-muted-foreground">Est. Days</p>
                      <p className="font-medium">{meter.estimated_days_remaining || "N/A"}</p>
                    </div>
                  </div>
                </div>
              ))
            )}
          </div>
        </div>

        {/* Meter Details */}
        <div className="lg:col-span-2 space-y-4">
          {selectedMeter ? (
            <>
              {/* Usage Stats */}
              <div className="bg-card border border-border/50 rounded-xl p-4">
                <div className="flex justify-between items-center mb-4">
                  <h2 className="font-semibold">Usage Statistics</h2>
                  <div className="flex gap-2">
                    {["week", "month", "year"].map((period) => (
                      <button key={period} onClick={() => { setHistoryPeriod(period); fetchMeterHistory(selectedMeter); }}
                        className={`px-3 py-1 text-sm rounded-lg transition-all ${historyPeriod === period ? "bg-emerald-500 text-white" : "bg-muted hover:bg-muted/80"}`}>
                        {period.charAt(0).toUpperCase() + period.slice(1)}
                      </button>
                    ))}
                  </div>
                </div>
                <div className="grid grid-cols-3 gap-4">
                  <div className="text-center p-3 bg-muted/30 rounded-lg">
                    <p className="text-2xl font-bold text-emerald-500">{meterHistory?.statistics?.total_units_consumed?.toFixed(1) || 0}</p>
                    <p className="text-xs text-muted-foreground">Units Consumed</p>
                  </div>
                  <div className="text-center p-3 bg-muted/30 rounded-lg">
                    <p className="text-2xl font-bold text-blue-500">{meterHistory?.statistics?.average_daily_usage?.toFixed(1) || 0}</p>
                    <p className="text-xs text-muted-foreground">Daily Average</p>
                  </div>
                  <div className="text-center p-3 bg-muted/30 rounded-lg">
                    <p className="text-2xl font-bold text-purple-500">{meterHistory?.statistics?.reading_count || 0}</p>
                    <p className="text-xs text-muted-foreground">Readings</p>
                  </div>
                </div>
              </div>

              {/* Alerts Section */}
              <div className="bg-card border border-border/50 rounded-xl p-4">
                <div className="flex justify-between items-center mb-4">
                  <h2 className="font-semibold">Alerts</h2>
                  <button onClick={() => setShowAddAlert(true)} className="flex items-center gap-1 text-sm text-emerald-500 hover:text-emerald-400">
                    <Plus className="w-4 h-4" /> Add Alert
                  </button>
                </div>
                {dashboard?.alerts?.filter(a => a.meter_number === selectedMeter.meter_number).length === 0 ? (
                  <p className="text-muted-foreground text-sm">No alerts configured for this meter</p>
                ) : (
                  <div className="space-y-2">
                    {dashboard?.alerts?.filter(a => a.meter_number === selectedMeter.meter_number).map((alert) => (
                      <div key={alert.id} className="flex items-center justify-between p-2 bg-muted/30 rounded-lg">
                        <div className="flex items-center gap-2">
                          {alert.alert_type === "low_balance" ? <AlertTriangle className="w-4 h-4 text-orange-500" /> : <TrendingUp className="w-4 h-4 text-red-500" />}
                          <span className="text-sm">{alert.alert_type === "low_balance" ? "Low Balance" : "High Usage"} Alert</span>
                        </div>
                        <span className="text-sm text-muted-foreground">Threshold: {alert.threshold}</span>
                      </div>
                    ))}
                  </div>
                )}
              </div>
            </>
          ) : (
            <div className="bg-card border border-border/50 rounded-xl p-8 text-center">
              <Gauge className="w-12 h-12 text-muted-foreground mx-auto mb-4" />
              <p className="text-muted-foreground">Select a meter to view details</p>
            </div>
          )}
        </div>
      </div>

      {/* Add Alert Modal */}
      <AnimatePresence>
        {showAddAlert && (
          <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }} className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
            <motion.div initial={{ scale: 0.9 }} animate={{ scale: 1 }} exit={{ scale: 0.9 }} className="bg-card border border-border/50 rounded-xl p-6 max-w-md w-full">
              <h3 className="text-lg font-semibold mb-4">Create Alert</h3>
              <div className="space-y-4">
                <div>
                  <label className="block text-sm font-medium mb-1">Alert Type</label>
                  <select value={alertForm.alert_type} onChange={(e) => setAlertForm({ ...alertForm, alert_type: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg">
                    <option value="low_balance">Low Balance</option>
                    <option value="high_usage">High Usage</option>
                  </select>
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">Threshold (units)</label>
                  <input type="number" value={alertForm.threshold} onChange={(e) => setAlertForm({ ...alertForm, threshold: parseFloat(e.target.value) })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg" />
                </div>
              </div>
              <div className="flex gap-2 mt-6">
                <button onClick={() => setShowAddAlert(false)} className="flex-1 py-2 bg-muted rounded-lg hover:bg-muted/80 transition-all">Cancel</button>
                <button onClick={createAlert} className="flex-1 py-2 bg-emerald-500 text-white rounded-lg hover:bg-emerald-600 transition-all">Create Alert</button>
              </div>
            </motion.div>
          </motion.div>
        )}
      </AnimatePresence>
    </motion.div>
  );
};

// ===================== ORGANIZATION CHEQUE PAYMENTS =====================
const OrganizationDashboard = () => {
  const [organizations, setOrganizations] = useState([]);
  const [selectedOrg, setSelectedOrg] = useState(null);
  const [orgDetails, setOrgDetails] = useState(null);
  const [loading, setLoading] = useState(true);
  const [showRegister, setShowRegister] = useState(false);
  const [showAddMeter, setShowAddMeter] = useState(false);
  const [showChequeRequest, setShowChequeRequest] = useState(false);
  const [registerForm, setRegisterForm] = useState({
    name: "", registration_number: "", tax_id: "", address: "", city: "",
    contact_person: "", contact_phone: "", contact_email: "", bank_name: "", bank_account: ""
  });
  const [meterForm, setMeterForm] = useState({ meter_number: "", provider_code: "ESCOM", meter_type: "electricity", location_name: "", address: "" });
  const [chequeForm, setChequeForm] = useState({ meters: [], cheque_number: "", cheque_date: "", bank_name: "", notes: "" });
  const [selectedMetersForPayment, setSelectedMetersForPayment] = useState([]);

  useEffect(() => { fetchOrganizations(); }, []);

  const fetchOrganizations = async () => {
    try {
      const response = await api.get("/organizations/my");
      setOrganizations(response.data);
      if (response.data.length > 0) {
        setSelectedOrg(response.data[0]);
        fetchOrgDetails(response.data[0].id);
      }
    } catch (error) {
      console.error("Failed to load organizations:", error);
    } finally {
      setLoading(false);
    }
  };

  const fetchOrgDetails = async (orgId) => {
    try {
      const response = await api.get(`/organizations/${orgId}`);
      setOrgDetails(response.data);
    } catch (error) {
      console.error("Failed to load organization details:", error);
    }
  };

  const registerOrganization = async () => {
    try {
      await api.post("/organizations/register", registerForm);
      toast.success("Organization registered successfully! Pending admin approval.");
      setShowRegister(false);
      fetchOrganizations();
    } catch (error) {
      toast.error(error.response?.data?.detail || "Failed to register organization");
    }
  };

  const addMeter = async () => {
    try {
      await api.post(`/organizations/${selectedOrg.id}/meters`, meterForm);
      toast.success("Meter added successfully");
      setShowAddMeter(false);
      fetchOrgDetails(selectedOrg.id);
    } catch (error) {
      toast.error(error.response?.data?.detail || "Failed to add meter");
    }
  };

  const submitChequeRequest = async () => {
    try {
      const metersData = selectedMetersForPayment.map(m => ({
        meter_number: m.meter_number,
        provider_code: m.provider_code,
        amount: m.paymentAmount || 0
      }));
      await api.post(`/organizations/${selectedOrg.id}/cheque-request`, {
        meters: metersData,
        cheque_number: chequeForm.cheque_number,
        cheque_date: chequeForm.cheque_date,
        bank_name: chequeForm.bank_name,
        notes: chequeForm.notes
      });
      toast.success("Cheque payment request submitted successfully");
      setShowChequeRequest(false);
      setSelectedMetersForPayment([]);
      fetchOrgDetails(selectedOrg.id);
    } catch (error) {
      toast.error(error.response?.data?.detail || "Failed to submit request");
    }
  };

  const toggleMeterForPayment = (meter) => {
    setSelectedMetersForPayment(prev => {
      const exists = prev.find(m => m.meter_number === meter.meter_number);
      if (exists) {
        return prev.filter(m => m.meter_number !== meter.meter_number);
      }
      return [...prev, { ...meter, paymentAmount: 0 }];
    });
  };

  const updateMeterPaymentAmount = (meterNumber, amount) => {
    setSelectedMetersForPayment(prev => prev.map(m => m.meter_number === meterNumber ? { ...m, paymentAmount: parseFloat(amount) || 0 } : m));
  };

  if (loading) {
    return (
      <div className="flex items-center justify-center py-20">
        <Loader2 className="w-8 h-8 animate-spin text-emerald-500" />
      </div>
    );
  }

  const totalChequeAmount = selectedMetersForPayment.reduce((sum, m) => sum + (m.paymentAmount || 0), 0);

  return (
    <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} className="space-y-6" data-testid="organization-dashboard">
      {/* Header */}
      <div className="flex justify-between items-center">
        <div>
          <h1 className="text-2xl font-bold">Organization Payments</h1>
          <p className="text-muted-foreground">Manage corporate utility payments via cheque</p>
        </div>
        {organizations.length === 0 && (
          <button onClick={() => setShowRegister(true)} className="flex items-center gap-2 px-4 py-2 bg-emerald-500 text-white rounded-lg hover:bg-emerald-600 transition-all">
            <Plus className="w-4 h-4" /> Register Organization
          </button>
        )}
      </div>

      {organizations.length === 0 ? (
        <div className="bg-card border border-border/50 rounded-xl p-8 text-center">
          <Users className="w-16 h-16 text-muted-foreground mx-auto mb-4" />
          <h2 className="text-xl font-semibold mb-2">No Organization Registered</h2>
          <p className="text-muted-foreground mb-4">Register your organization to enable cheque payments for bulk utility purchases.</p>
          <button onClick={() => setShowRegister(true)} className="px-6 py-2 bg-emerald-500 text-white rounded-lg hover:bg-emerald-600 transition-all">
            Register Organization
          </button>
        </div>
      ) : (
        <div className="grid grid-cols-1 lg:grid-cols-3 gap-6">
          {/* Organization Selector */}
          <div className="bg-card border border-border/50 rounded-xl p-4">
            <h2 className="font-semibold mb-4">Your Organizations</h2>
            <div className="space-y-2">
              {organizations.map((org) => (
                <div key={org.id} onClick={() => { setSelectedOrg(org); fetchOrgDetails(org.id); }}
                  className={`p-3 rounded-lg border cursor-pointer transition-all ${selectedOrg?.id === org.id ? "border-emerald-500 bg-emerald-500/10" : "border-border/50 hover:bg-muted/50"}`}>
                  <div className="flex items-center justify-between">
                    <span className="font-medium">{org.name}</span>
                    <span className={`text-xs px-2 py-0.5 rounded-full ${org.status === "approved" ? "bg-emerald-500/20 text-emerald-500" : org.status === "pending" ? "bg-yellow-500/20 text-yellow-500" : "bg-red-500/20 text-red-500"}`}>
                      {org.status}
                    </span>
                  </div>
                  <p className="text-xs text-muted-foreground mt-1">{org.registration_number}</p>
                </div>
              ))}
            </div>
          </div>

          {/* Organization Details */}
          <div className="lg:col-span-2 space-y-4">
            {selectedOrg && orgDetails ? (
              <>
                {/* Org Info Card */}
                <div className="bg-card border border-border/50 rounded-xl p-4">
                  <div className="flex justify-between items-start mb-4">
                    <div>
                      <h2 className="text-lg font-semibold">{orgDetails.organization?.name}</h2>
                      <p className="text-sm text-muted-foreground">{orgDetails.organization?.address}, {orgDetails.organization?.city}</p>
                    </div>
                    {orgDetails.organization?.status === "approved" && (
                      <div className="text-right">
                        <p className="text-sm text-muted-foreground">Credit Limit</p>
                        <p className="font-semibold">MWK {(orgDetails.organization?.credit_limit || 0).toLocaleString()}</p>
                      </div>
                    )}
                  </div>
                  <div className="grid grid-cols-2 md:grid-cols-4 gap-4 text-sm">
                    <div>
                      <p className="text-muted-foreground">Contact</p>
                      <p className="font-medium">{orgDetails.organization?.contact_person}</p>
                    </div>
                    <div>
                      <p className="text-muted-foreground">Phone</p>
                      <p className="font-medium">{orgDetails.organization?.contact_phone}</p>
                    </div>
                    <div>
                      <p className="text-muted-foreground">Meters</p>
                      <p className="font-medium">{orgDetails.meters?.length || 0}</p>
                    </div>
                    <div>
                      <p className="text-muted-foreground">Pending Requests</p>
                      <p className="font-medium">{orgDetails.pending_requests?.length || 0}</p>
                    </div>
                  </div>
                </div>

                {/* Meters Section */}
                <div className="bg-card border border-border/50 rounded-xl p-4">
                  <div className="flex justify-between items-center mb-4">
                    <h2 className="font-semibold">Organization Meters</h2>
                    <div className="flex gap-2">
                      {selectedMetersForPayment.length > 0 && (
                        <button onClick={() => setShowChequeRequest(true)} className="flex items-center gap-1 px-3 py-1 bg-blue-500 text-white rounded-lg text-sm hover:bg-blue-600 transition-all">
                          <FileText className="w-4 h-4" /> Create Cheque Request ({selectedMetersForPayment.length})
                        </button>
                      )}
                      <button onClick={() => setShowAddMeter(true)} className="flex items-center gap-1 px-3 py-1 bg-emerald-500 text-white rounded-lg text-sm hover:bg-emerald-600 transition-all">
                        <Plus className="w-4 h-4" /> Add Meter
                      </button>
                    </div>
                  </div>
                  {orgDetails.meters?.length === 0 ? (
                    <p className="text-muted-foreground text-sm">No meters added yet</p>
                  ) : (
                    <div className="space-y-2">
                      {orgDetails.meters?.map((meter) => {
                        const isSelected = selectedMetersForPayment.find(m => m.meter_number === meter.meter_number);
                        return (
                          <div key={meter.id} className={`flex items-center justify-between p-3 rounded-lg border transition-all ${isSelected ? "border-blue-500 bg-blue-500/10" : "border-border/50 hover:bg-muted/50"}`}>
                            <div className="flex items-center gap-3">
                              <input type="checkbox" checked={!!isSelected} onChange={() => toggleMeterForPayment(meter)} className="w-4 h-4 rounded" />
                              <div className={`p-2 rounded-lg ${meter.meter_type === "electricity" ? "bg-yellow-500/10" : "bg-blue-500/10"}`}>
                                {meter.meter_type === "electricity" ? <Zap className="w-4 h-4 text-yellow-500" /> : <Droplets className="w-4 h-4 text-blue-500" />}
                              </div>
                              <div>
                                <p className="font-medium text-sm">{meter.meter_number}</p>
                                <p className="text-xs text-muted-foreground">{meter.location_name}</p>
                              </div>
                            </div>
                            <span className="text-xs text-muted-foreground">{meter.provider_code}</span>
                          </div>
                        );
                      })}
                    </div>
                  )}
                </div>

                {/* Pending Requests */}
                {orgDetails.pending_requests?.length > 0 && (
                  <div className="bg-card border border-border/50 rounded-xl p-4">
                    <h2 className="font-semibold mb-4">Pending Cheque Requests</h2>
                    <div className="space-y-2">
                      {orgDetails.pending_requests.map((req) => (
                        <div key={req.id} className="flex items-center justify-between p-3 rounded-lg border border-border/50">
                          <div>
                            <p className="font-medium text-sm">{req.request_number}</p>
                            <p className="text-xs text-muted-foreground">{req.meters?.length} meters • MWK {req.total_amount.toLocaleString()}</p>
                          </div>
                          <span className={`text-xs px-2 py-0.5 rounded-full ${req.status === "approved" ? "bg-emerald-500/20 text-emerald-500" : req.status === "processing" ? "bg-blue-500/20 text-blue-500" : "bg-yellow-500/20 text-yellow-500"}`}>
                            {req.status}
                          </span>
                        </div>
                      ))}
                    </div>
                  </div>
                )}
              </>
            ) : (
              <div className="bg-card border border-border/50 rounded-xl p-8 text-center">
                <Users className="w-12 h-12 text-muted-foreground mx-auto mb-4" />
                <p className="text-muted-foreground">Select an organization to view details</p>
              </div>
            )}
          </div>
        </div>
      )}

      {/* Register Organization Modal */}
      <AnimatePresence>
        {showRegister && (
          <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }} className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4 overflow-y-auto">
            <motion.div initial={{ scale: 0.9 }} animate={{ scale: 1 }} exit={{ scale: 0.9 }} className="bg-card border border-border/50 rounded-xl p-6 max-w-2xl w-full my-8">
              <h3 className="text-lg font-semibold mb-4">Register Organization</h3>
              <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                <div>
                  <label className="block text-sm font-medium mb-1">Organization Name *</label>
                  <input type="text" value={registerForm.name} onChange={(e) => setRegisterForm({ ...registerForm, name: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg" placeholder="Company Ltd" />
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">Registration Number *</label>
                  <input type="text" value={registerForm.registration_number} onChange={(e) => setRegisterForm({ ...registerForm, registration_number: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg" placeholder="REG-12345" />
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">Tax ID</label>
                  <input type="text" value={registerForm.tax_id} onChange={(e) => setRegisterForm({ ...registerForm, tax_id: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg" placeholder="TAX-12345" />
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">City *</label>
                  <input type="text" value={registerForm.city} onChange={(e) => setRegisterForm({ ...registerForm, city: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg" placeholder="Lilongwe" />
                </div>
                <div className="md:col-span-2">
                  <label className="block text-sm font-medium mb-1">Address *</label>
                  <input type="text" value={registerForm.address} onChange={(e) => setRegisterForm({ ...registerForm, address: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg" placeholder="123 Business Street" />
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">Contact Person *</label>
                  <input type="text" value={registerForm.contact_person} onChange={(e) => setRegisterForm({ ...registerForm, contact_person: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg" placeholder="John Doe" />
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">Contact Phone *</label>
                  <input type="text" value={registerForm.contact_phone} onChange={(e) => setRegisterForm({ ...registerForm, contact_phone: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg" placeholder="0999123456" />
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">Contact Email *</label>
                  <input type="email" value={registerForm.contact_email} onChange={(e) => setRegisterForm({ ...registerForm, contact_email: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg" placeholder="finance@company.com" />
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">Bank Name</label>
                  <input type="text" value={registerForm.bank_name} onChange={(e) => setRegisterForm({ ...registerForm, bank_name: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg" placeholder="National Bank" />
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">Bank Account</label>
                  <input type="text" value={registerForm.bank_account} onChange={(e) => setRegisterForm({ ...registerForm, bank_account: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg" placeholder="1234567890" />
                </div>
              </div>
              <div className="flex gap-2 mt-6">
                <button onClick={() => setShowRegister(false)} className="flex-1 py-2 bg-muted rounded-lg hover:bg-muted/80 transition-all">Cancel</button>
                <button onClick={registerOrganization} className="flex-1 py-2 bg-emerald-500 text-white rounded-lg hover:bg-emerald-600 transition-all">Register</button>
              </div>
            </motion.div>
          </motion.div>
        )}
      </AnimatePresence>

      {/* Add Meter Modal */}
      <AnimatePresence>
        {showAddMeter && (
          <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }} className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
            <motion.div initial={{ scale: 0.9 }} animate={{ scale: 1 }} exit={{ scale: 0.9 }} className="bg-card border border-border/50 rounded-xl p-6 max-w-md w-full">
              <h3 className="text-lg font-semibold mb-4">Add Meter</h3>
              <div className="space-y-4">
                <div>
                  <label className="block text-sm font-medium mb-1">Meter Number</label>
                  <input type="text" value={meterForm.meter_number} onChange={(e) => setMeterForm({ ...meterForm, meter_number: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg" />
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">Provider</label>
                  <select value={meterForm.provider_code} onChange={(e) => setMeterForm({ ...meterForm, provider_code: e.target.value, meter_type: e.target.value.includes("ESCOM") ? "electricity" : "water" })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg">
                    <option value="ESCOM">ESCOM (Electricity)</option>
                    <option value="LLWB">Lilongwe Water Board</option>
                    <option value="BWB">Blantyre Water Board</option>
                  </select>
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">Location Name</label>
                  <input type="text" value={meterForm.location_name} onChange={(e) => setMeterForm({ ...meterForm, location_name: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg" placeholder="Head Office" />
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">Address</label>
                  <input type="text" value={meterForm.address} onChange={(e) => setMeterForm({ ...meterForm, address: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg" placeholder="Building address" />
                </div>
              </div>
              <div className="flex gap-2 mt-6">
                <button onClick={() => setShowAddMeter(false)} className="flex-1 py-2 bg-muted rounded-lg hover:bg-muted/80 transition-all">Cancel</button>
                <button onClick={addMeter} className="flex-1 py-2 bg-emerald-500 text-white rounded-lg hover:bg-emerald-600 transition-all">Add Meter</button>
              </div>
            </motion.div>
          </motion.div>
        )}
      </AnimatePresence>

      {/* Create Cheque Request Modal */}
      <AnimatePresence>
        {showChequeRequest && (
          <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }} className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4 overflow-y-auto">
            <motion.div initial={{ scale: 0.9 }} animate={{ scale: 1 }} exit={{ scale: 0.9 }} className="bg-card border border-border/50 rounded-xl p-6 max-w-2xl w-full my-8">
              <h3 className="text-lg font-semibold mb-4">Create Cheque Payment Request</h3>
              
              {/* Selected Meters with Amount Input */}
              <div className="mb-4">
                <label className="block text-sm font-medium mb-2">Meters to Pay</label>
                <div className="space-y-2 max-h-48 overflow-y-auto">
                  {selectedMetersForPayment.map((meter) => (
                    <div key={meter.meter_number} className="flex items-center justify-between p-2 bg-muted/30 rounded-lg">
                      <div className="flex items-center gap-2">
                        {meter.meter_type === "electricity" ? <Zap className="w-4 h-4 text-yellow-500" /> : <Droplets className="w-4 h-4 text-blue-500" />}
                        <div>
                          <p className="text-sm font-medium">{meter.meter_number}</p>
                          <p className="text-xs text-muted-foreground">{meter.location_name}</p>
                        </div>
                      </div>
                      <div className="flex items-center gap-2">
                        <span className="text-sm">MWK</span>
                        <input type="number" value={meter.paymentAmount || ""} onChange={(e) => updateMeterPaymentAmount(meter.meter_number, e.target.value)}
                          className="w-32 p-1 bg-background border border-border/50 rounded text-right" placeholder="0" />
                      </div>
                    </div>
                  ))}
                </div>
                <div className="mt-2 text-right">
                  <span className="font-semibold">Total: MWK {totalChequeAmount.toLocaleString()}</span>
                </div>
              </div>

              <div className="grid grid-cols-2 gap-4">
                <div>
                  <label className="block text-sm font-medium mb-1">Cheque Number</label>
                  <input type="text" value={chequeForm.cheque_number} onChange={(e) => setChequeForm({ ...chequeForm, cheque_number: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg" placeholder="CHQ-001234" />
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">Cheque Date</label>
                  <input type="date" value={chequeForm.cheque_date} onChange={(e) => setChequeForm({ ...chequeForm, cheque_date: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg" />
                </div>
                <div>
                  <label className="block text-sm font-medium mb-1">Bank Name</label>
                  <input type="text" value={chequeForm.bank_name} onChange={(e) => setChequeForm({ ...chequeForm, bank_name: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg" placeholder="National Bank" />
                </div>
                <div className="col-span-2">
                  <label className="block text-sm font-medium mb-1">Notes</label>
                  <textarea value={chequeForm.notes} onChange={(e) => setChequeForm({ ...chequeForm, notes: e.target.value })}
                    className="w-full p-2 bg-background border border-border/50 rounded-lg" rows={2} placeholder="Additional notes..." />
                </div>
              </div>
              <div className="flex gap-2 mt-6">
                <button onClick={() => setShowChequeRequest(false)} className="flex-1 py-2 bg-muted rounded-lg hover:bg-muted/80 transition-all">Cancel</button>
                <button onClick={submitChequeRequest} disabled={totalChequeAmount === 0} className="flex-1 py-2 bg-emerald-500 text-white rounded-lg hover:bg-emerald-600 transition-all disabled:opacity-50">
                  Submit Request
                </button>
              </div>
            </motion.div>
          </motion.div>
        )}
      </AnimatePresence>
    </motion.div>
  );
};

// ===================== SMART AUTOMATION DASHBOARD =====================
const SmartAutomationDashboard = () => {
  const [autoPayRules, setAutoPayRules] = useState([]);
  const [predictions, setPredictions] = useState({});
  const [insights, setInsights] = useState(null);
  const [groups, setGroups] = useState([]);
  const [beneficiaries, setBeneficiaries] = useState([]);
  const [fraudAlerts, setFraudAlerts] = useState([]);
  const [securitySettings, setSecuritySettings] = useState({});
  const [loading, setLoading] = useState(true);
  const [activeTab, setActiveTab] = useState("automation");
  const [showAddRule, setShowAddRule] = useState(false);
  const [showAddGroup, setShowAddGroup] = useState(false);
  const [showAddBeneficiary, setShowAddBeneficiary] = useState(false);
  const [ruleForm, setRuleForm] = useState({ meter_number: "", provider_code: "ESCOM", rule_name: "", trigger_type: "low_balance", payment_amount: 5000, balance_threshold: 50 });
  const [groupForm, setGroupForm] = useState({ name: "", group_type: "household", description: "", split_method: "equal" });
  const [beneficiaryForm, setBeneficiaryForm] = useState({ meter_number: "", provider_code: "ESCOM", nickname: "" });

  useEffect(() => { fetchData(); }, []);

  const fetchData = async () => {
    setLoading(true);
    try {
      const [rulesRes, insightsRes, groupsRes, beneficiariesRes, alertsRes, settingsRes] = await Promise.all([
        api.get("/automation/auto-pay-rules").catch(() => ({ data: [] })),
        api.get("/insights/dashboard").catch(() => ({ data: null })),
        api.get("/groups").catch(() => ({ data: [] })),
        api.get("/beneficiaries").catch(() => ({ data: [] })),
        api.get("/security/fraud-alerts").catch(() => ({ data: [] })),
        api.get("/security/settings").catch(() => ({ data: {} }))
      ]);
      setAutoPayRules(rulesRes.data || []);
      setInsights(insightsRes.data);
      setGroups(groupsRes.data || []);
      setBeneficiaries(beneficiariesRes.data || []);
      setFraudAlerts(alertsRes.data?.filter(a => !a.is_resolved) || []);
      setSecuritySettings(settingsRes.data || {});
    } finally {
      setLoading(false);
    }
  };

  const createAutoPayRule = async () => {
    try {
      await api.post("/automation/auto-pay-rules", null, { params: ruleForm });
      toast.success("Auto-pay rule created");
      setShowAddRule(false);
      fetchData();
    } catch (error) {
      toast.error("Failed to create rule");
    }
  };

  const toggleRule = async (ruleId) => {
    await api.put(`/automation/auto-pay-rules/${ruleId}/toggle`);
    fetchData();
  };

  const deleteRule = async (ruleId) => {
    if (!window.confirm("Delete this auto-pay rule?")) return;
    await api.delete(`/automation/auto-pay-rules/${ruleId}`);
    fetchData();
  };

  const createGroup = async () => {
    try {
      await api.post("/groups", null, { params: groupForm });
      toast.success("Group created");
      setShowAddGroup(false);
      fetchData();
    } catch (error) {
      toast.error("Failed to create group");
    }
  };

  const addBeneficiary = async () => {
    try {
      await api.post("/beneficiaries", null, { params: beneficiaryForm });
      toast.success("Beneficiary added");
      setShowAddBeneficiary(false);
      fetchData();
    } catch (error) {
      toast.error(error.response?.data?.detail || "Failed to add beneficiary");
    }
  };

  const updateSecuritySettings = async (updates) => {
    try {
      await api.put("/security/settings", null, { params: updates });
      setSecuritySettings(prev => ({ ...prev, ...updates }));
      toast.success("Settings updated");
    } catch (error) {
      toast.error("Failed to update settings");
    }
  };

  if (loading) return <div className="flex items-center justify-center py-20"><Loader2 className="w-8 h-8 animate-spin text-emerald-500" /></div>;

  const tabs = [
    { id: "automation", label: "Smart Automation", icon: Zap },
    { id: "groups", label: "Group Payments", icon: Users },
    { id: "security", label: "Security & Trust", icon: Shield },
    { id: "insights", label: "Usage Insights", icon: BarChart3 }
  ];

  return (
    <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} className="space-y-6" data-testid="smart-dashboard">
      <div>
        <h1 className="text-2xl font-bold">Smart Utility Assistant</h1>
        <p className="text-muted-foreground">Automation, insights, and fraud protection</p>
      </div>

      {/* Tabs */}
      <div className="flex gap-2 overflow-x-auto pb-2">
        {tabs.map(tab => (
          <button key={tab.id} onClick={() => setActiveTab(tab.id)}
            className={`flex items-center gap-2 px-4 py-2 rounded-lg whitespace-nowrap transition-all ${activeTab === tab.id ? "bg-emerald-500 text-white" : "bg-card border border-border/50 hover:bg-muted"}`}>
            <tab.icon className="w-4 h-4" />
            {tab.label}
          </button>
        ))}
      </div>

      {/* Fraud Alerts Banner */}
      {fraudAlerts.length > 0 && (
        <div className="bg-red-500/10 border border-red-500/30 rounded-xl p-4">
          <div className="flex items-center gap-3">
            <AlertTriangle className="w-6 h-6 text-red-500" />
            <div className="flex-1">
              <p className="font-semibold text-red-500">{fraudAlerts.length} Security Alert(s)</p>
              <p className="text-sm text-muted-foreground">{fraudAlerts[0]?.description}</p>
            </div>
            <button onClick={() => setActiveTab("security")} className="px-3 py-1 bg-red-500 text-white rounded-lg text-sm">Review</button>
          </div>
        </div>
      )}

      {/* Tab Content */}
      {activeTab === "automation" && (
        <div className="space-y-6">
          {/* Auto-Pay Rules */}
          <div className="bg-card border border-border/50 rounded-xl p-4">
            <div className="flex justify-between items-center mb-4">
              <h2 className="font-semibold flex items-center gap-2"><Zap className="w-5 h-5 text-yellow-500" /> Auto-Pay Rules</h2>
              <button onClick={() => setShowAddRule(true)} className="flex items-center gap-1 px-3 py-1 bg-emerald-500 text-white rounded-lg text-sm"><Plus className="w-4 h-4" /> Add Rule</button>
            </div>
            {autoPayRules.length === 0 ? (
              <div className="text-center py-8">
                <Zap className="w-12 h-12 text-muted-foreground mx-auto mb-3" />
                <p className="font-medium">No auto-pay rules yet</p>
                <p className="text-sm text-muted-foreground">Set up rules to automatically pay when balance is low</p>
              </div>
            ) : (
              <div className="space-y-3">
                {autoPayRules.map(rule => (
                  <div key={rule.id} className="flex items-center justify-between p-3 bg-muted/30 rounded-lg">
                    <div className="flex items-center gap-3">
                      <div className={`w-3 h-3 rounded-full ${rule.is_active ? "bg-emerald-500" : "bg-gray-400"}`} />
                      <div>
                        <p className="font-medium">{rule.rule_name}</p>
                        <p className="text-xs text-muted-foreground">{rule.meter_number} • Pay MWK {rule.payment_amount?.toLocaleString()} when balance &lt; {rule.balance_threshold} units</p>
                      </div>
                    </div>
                    <div className="flex items-center gap-2">
                      <button onClick={() => toggleRule(rule.id)} className={`px-3 py-1 rounded-lg text-sm ${rule.is_active ? "bg-emerald-500/20 text-emerald-500" : "bg-muted"}`}>
                        {rule.is_active ? "Active" : "Paused"}
                      </button>
                      <button onClick={() => deleteRule(rule.id)} className="p-1 hover:bg-red-500/20 rounded text-red-500"><X className="w-4 h-4" /></button>
                    </div>
                  </div>
                ))}
              </div>
            )}
          </div>

          {/* Bill Predictions */}
          {insights?.summary && (
            <div className="bg-card border border-border/50 rounded-xl p-4">
              <h2 className="font-semibold flex items-center gap-2 mb-4"><TrendingUp className="w-5 h-5 text-blue-500" /> Spending Predictions</h2>
              <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
                <div className="text-center p-3 bg-muted/30 rounded-lg">
                  <p className="text-2xl font-bold text-emerald-500">MWK {(insights.summary.this_month_total || 0).toLocaleString()}</p>
                  <p className="text-xs text-muted-foreground">This Month</p>
                </div>
                <div className="text-center p-3 bg-muted/30 rounded-lg">
                  <p className="text-2xl font-bold text-blue-500">MWK {(insights.summary.last_month_total || 0).toLocaleString()}</p>
                  <p className="text-xs text-muted-foreground">Last Month</p>
                </div>
                <div className="text-center p-3 bg-muted/30 rounded-lg">
                  <p className={`text-2xl font-bold ${insights.summary.change_percentage > 0 ? "text-red-500" : "text-emerald-500"}`}>
                    {insights.summary.change_percentage > 0 ? "+" : ""}{insights.summary.change_percentage?.toFixed(1)}%
                  </p>
                  <p className="text-xs text-muted-foreground">Change</p>
                </div>
                <div className="text-center p-3 bg-muted/30 rounded-lg">
                  <p className="text-2xl font-bold text-purple-500">{insights.summary.transaction_count || 0}</p>
                  <p className="text-xs text-muted-foreground">Transactions</p>
                </div>
              </div>
            </div>
          )}

          {/* Cost Saving Tips */}
          {insights?.tips && insights.tips.length > 0 && (
            <div className="bg-card border border-border/50 rounded-xl p-4">
              <h2 className="font-semibold flex items-center gap-2 mb-4"><Lightbulb className="w-5 h-5 text-yellow-500" /> Smart Tips</h2>
              <div className="space-y-3">
                {insights.tips.map((tip, i) => (
                  <div key={i} className={`flex items-start gap-3 p-3 rounded-lg ${tip.type === "warning" ? "bg-orange-500/10" : tip.type === "success" ? "bg-emerald-500/10" : "bg-red-500/10"}`}>
                    {tip.type === "success" ? <TrendingDown className="w-5 h-5 text-emerald-500 mt-0.5" /> : <AlertTriangle className="w-5 h-5 text-orange-500 mt-0.5" />}
                    <div>
                      <p className="font-medium">{tip.title}</p>
                      <p className="text-sm text-muted-foreground">{tip.description}</p>
                    </div>
                  </div>
                ))}
              </div>
            </div>
          )}
        </div>
      )}

      {activeTab === "groups" && (
        <div className="space-y-6">
          <div className="bg-card border border-border/50 rounded-xl p-4">
            <div className="flex justify-between items-center mb-4">
              <h2 className="font-semibold flex items-center gap-2"><Users className="w-5 h-5 text-blue-500" /> Payment Groups</h2>
              <button onClick={() => setShowAddGroup(true)} className="flex items-center gap-1 px-3 py-1 bg-emerald-500 text-white rounded-lg text-sm"><Plus className="w-4 h-4" /> Create Group</button>
            </div>
            {groups.length === 0 ? (
              <div className="text-center py-8">
                <Users className="w-12 h-12 text-muted-foreground mx-auto mb-3" />
                <p className="font-medium">No payment groups</p>
                <p className="text-sm text-muted-foreground">Create a group to split bills with roommates, family, or community</p>
              </div>
            ) : (
              <div className="space-y-3">
                {groups.map(group => (
                  <div key={group.id} className="p-4 bg-muted/30 rounded-lg">
                    <div className="flex justify-between items-start mb-2">
                      <div>
                        <p className="font-semibold">{group.name}</p>
                        <p className="text-xs text-muted-foreground">{group.group_type} • {group.members?.length || 0} members • {group.split_method} split</p>
                      </div>
                      <span className="text-xs px-2 py-0.5 rounded-full bg-emerald-500/20 text-emerald-500">Active</span>
                    </div>
                    {group.description && <p className="text-sm text-muted-foreground mb-2">{group.description}</p>}
                    <div className="flex gap-2 mt-3">
                      <button className="text-xs px-2 py-1 bg-muted rounded">Add Member</button>
                      <button className="text-xs px-2 py-1 bg-muted rounded">Add Meter</button>
                      <button className="text-xs px-2 py-1 bg-blue-500/20 text-blue-500 rounded">Create Split Bill</button>
                    </div>
                  </div>
                ))}
              </div>
            )}
          </div>
        </div>
      )}

      {activeTab === "security" && (
        <div className="space-y-6">
          {/* Fraud Alerts */}
          <div className="bg-card border border-border/50 rounded-xl p-4">
            <h2 className="font-semibold flex items-center gap-2 mb-4"><AlertTriangle className="w-5 h-5 text-red-500" /> Security Alerts</h2>
            {fraudAlerts.length === 0 ? (
              <div className="text-center py-6 text-emerald-500">
                <CheckCircle className="w-12 h-12 mx-auto mb-2" />
                <p className="font-medium">All Clear!</p>
                <p className="text-sm text-muted-foreground">No security issues detected</p>
              </div>
            ) : (
              <div className="space-y-3">
                {fraudAlerts.map(alert => (
                  <div key={alert.id} className={`p-3 rounded-lg border ${alert.risk_level === "high" ? "bg-red-500/10 border-red-500/30" : alert.risk_level === "medium" ? "bg-orange-500/10 border-orange-500/30" : "bg-yellow-500/10 border-yellow-500/30"}`}>
                    <div className="flex justify-between items-start">
                      <div>
                        <p className="font-medium">{alert.alert_type.replace("_", " ").toUpperCase()}</p>
                        <p className="text-sm text-muted-foreground">{alert.description}</p>
                      </div>
                      <span className={`text-xs px-2 py-0.5 rounded-full ${alert.risk_level === "high" ? "bg-red-500 text-white" : alert.risk_level === "medium" ? "bg-orange-500 text-white" : "bg-yellow-500 text-black"}`}>
                        {alert.risk_level}
                      </span>
                    </div>
                  </div>
                ))}
              </div>
            )}
          </div>

          {/* Trusted Beneficiaries */}
          <div className="bg-card border border-border/50 rounded-xl p-4">
            <div className="flex justify-between items-center mb-4">
              <h2 className="font-semibold flex items-center gap-2"><Star className="w-5 h-5 text-yellow-500" /> Trusted Beneficiaries</h2>
              <button onClick={() => setShowAddBeneficiary(true)} className="flex items-center gap-1 px-3 py-1 bg-emerald-500 text-white rounded-lg text-sm"><Plus className="w-4 h-4" /> Add</button>
            </div>
            {beneficiaries.length === 0 ? (
              <p className="text-sm text-muted-foreground">Add trusted meter numbers to avoid fraud alerts</p>
            ) : (
              <div className="flex flex-wrap gap-2">
                {beneficiaries.map(b => (
                  <div key={b.id} className="flex items-center gap-2 px-3 py-2 bg-muted/30 rounded-lg">
                    <Star className="w-4 h-4 text-yellow-500" />
                    <div>
                      <p className="text-sm font-medium">{b.nickname}</p>
                      <p className="text-xs text-muted-foreground">{b.meter_number}</p>
                    </div>
                  </div>
                ))}
              </div>
            )}
          </div>

          {/* Security Settings */}
          <div className="bg-card border border-border/50 rounded-xl p-4">
            <h2 className="font-semibold flex items-center gap-2 mb-4"><Shield className="w-5 h-5 text-emerald-500" /> Security Settings</h2>
            <div className="space-y-4">
              <div className="flex items-center justify-between">
                <div>
                  <p className="font-medium">Confirm large transactions</p>
                  <p className="text-xs text-muted-foreground">Require confirmation for transactions above MWK {(securitySettings.require_confirmation_above || 50000).toLocaleString()}</p>
                </div>
                <input type="number" value={securitySettings.require_confirmation_above || 50000}
                  onChange={(e) => updateSecuritySettings({ require_confirmation_above: parseFloat(e.target.value) })}
                  className="w-32 p-2 bg-background border border-border/50 rounded-lg text-right" />
              </div>
              <div className="flex items-center justify-between">
                <div>
                  <p className="font-medium">Daily transaction limit</p>
                  <p className="text-xs text-muted-foreground">Maximum transactions per day</p>
                </div>
                <input type="number" value={securitySettings.max_daily_transactions || 10}
                  onChange={(e) => updateSecuritySettings({ max_daily_transactions: parseInt(e.target.value) })}
                  className="w-24 p-2 bg-background border border-border/50 rounded-lg text-right" />
              </div>
              <div className="flex items-center justify-between">
                <div>
                  <p className="font-medium">Daily spending limit</p>
                  <p className="text-xs text-muted-foreground">Maximum amount per day</p>
                </div>
                <input type="number" value={securitySettings.max_daily_amount || 500000}
                  onChange={(e) => updateSecuritySettings({ max_daily_amount: parseFloat(e.target.value) })}
                  className="w-36 p-2 bg-background border border-border/50 rounded-lg text-right" />
              </div>
            </div>
          </div>
        </div>
      )}

      {activeTab === "insights" && insights && (
        <div className="space-y-6">
          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            <div className="bg-card border border-border/50 rounded-xl p-4">
              <h2 className="font-semibold mb-4">Spending by Provider</h2>
              <div className="space-y-3">
                {Object.entries(insights.by_provider || {}).map(([provider, data]) => (
                  <div key={provider} className="flex items-center justify-between">
                    <div className="flex items-center gap-2">
                      {provider.toLowerCase().includes("escom") ? <Zap className="w-4 h-4 text-yellow-500" /> : <Droplets className="w-4 h-4 text-blue-500" />}
                      <span>{provider}</span>
                    </div>
                    <div className="text-right">
                      <p className="font-semibold">MWK {data.total?.toLocaleString()}</p>
                      <p className="text-xs text-muted-foreground">{data.count} payments</p>
                    </div>
                  </div>
                ))}
              </div>
            </div>
            <div className="bg-card border border-border/50 rounded-xl p-4">
              <h2 className="font-semibold mb-4">Quick Stats</h2>
              <div className="space-y-3">
                <div className="flex justify-between"><span className="text-muted-foreground">Total Spent (All Time)</span><span className="font-semibold">MWK {insights.summary?.total_spent_all_time?.toLocaleString()}</span></div>
                <div className="flex justify-between"><span className="text-muted-foreground">Average Transaction</span><span className="font-semibold">MWK {insights.summary?.average_transaction?.toLocaleString()}</span></div>
                <div className="flex justify-between"><span className="text-muted-foreground">Total Transactions</span><span className="font-semibold">{insights.summary?.transaction_count}</span></div>
              </div>
            </div>
          </div>

          {/* Low Balance Meters */}
          {insights.low_balance_meters?.length > 0 && (
            <div className="bg-orange-500/10 border border-orange-500/30 rounded-xl p-4">
              <h2 className="font-semibold flex items-center gap-2 mb-3"><AlertTriangle className="w-5 h-5 text-orange-500" /> Low Balance Meters</h2>
              <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
                {insights.low_balance_meters.map((meter, i) => (
                  <div key={i} className="flex items-center justify-between p-3 bg-background rounded-lg">
                    <div>
                      <p className="font-medium">{meter.meter_number}</p>
                      <p className="text-xs text-muted-foreground">{meter.provider_code}</p>
                    </div>
                    <div className="text-right">
                      <p className="font-semibold text-orange-500">{meter.balance_units?.toFixed(1)} units</p>
                      <p className="text-xs text-muted-foreground">~{meter.estimated_days_remaining || "?"} days</p>
                    </div>
                  </div>
                ))}
              </div>
            </div>
          )}
        </div>
      )}

      {/* Add Rule Modal */}
      <AnimatePresence>
        {showAddRule && (
          <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }} className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
            <motion.div initial={{ scale: 0.9 }} animate={{ scale: 1 }} exit={{ scale: 0.9 }} className="bg-card border border-border/50 rounded-xl p-6 max-w-md w-full">
              <h3 className="text-lg font-semibold mb-4">Create Auto-Pay Rule</h3>
              <div className="space-y-4">
                <input placeholder="Rule Name (e.g., Home Electricity)" value={ruleForm.rule_name} onChange={e => setRuleForm({...ruleForm, rule_name: e.target.value})} className="w-full p-2 bg-background border border-border/50 rounded-lg" />
                <input placeholder="Meter Number" value={ruleForm.meter_number} onChange={e => setRuleForm({...ruleForm, meter_number: e.target.value})} className="w-full p-2 bg-background border border-border/50 rounded-lg" />
                <select value={ruleForm.provider_code} onChange={e => setRuleForm({...ruleForm, provider_code: e.target.value})} className="w-full p-2 bg-background border border-border/50 rounded-lg">
                  <option value="ESCOM">ESCOM (Electricity)</option>
                  <option value="LLWB">Lilongwe Water Board</option>
                </select>
                <div className="grid grid-cols-2 gap-4">
                  <div>
                    <label className="text-xs text-muted-foreground">When balance below</label>
                    <input type="number" placeholder="50" value={ruleForm.balance_threshold} onChange={e => setRuleForm({...ruleForm, balance_threshold: parseFloat(e.target.value)})} className="w-full p-2 bg-background border border-border/50 rounded-lg" />
                  </div>
                  <div>
                    <label className="text-xs text-muted-foreground">Pay amount (MWK)</label>
                    <input type="number" placeholder="5000" value={ruleForm.payment_amount} onChange={e => setRuleForm({...ruleForm, payment_amount: parseFloat(e.target.value)})} className="w-full p-2 bg-background border border-border/50 rounded-lg" />
                  </div>
                </div>
              </div>
              <div className="flex gap-2 mt-6">
                <button onClick={() => setShowAddRule(false)} className="flex-1 py-2 bg-muted rounded-lg">Cancel</button>
                <button onClick={createAutoPayRule} className="flex-1 py-2 bg-emerald-500 text-white rounded-lg">Create Rule</button>
              </div>
            </motion.div>
          </motion.div>
        )}
      </AnimatePresence>

      {/* Add Group Modal */}
      <AnimatePresence>
        {showAddGroup && (
          <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }} className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
            <motion.div initial={{ scale: 0.9 }} animate={{ scale: 1 }} exit={{ scale: 0.9 }} className="bg-card border border-border/50 rounded-xl p-6 max-w-md w-full">
              <h3 className="text-lg font-semibold mb-4">Create Payment Group</h3>
              <div className="space-y-4">
                <input placeholder="Group Name" value={groupForm.name} onChange={e => setGroupForm({...groupForm, name: e.target.value})} className="w-full p-2 bg-background border border-border/50 rounded-lg" />
                <select value={groupForm.group_type} onChange={e => setGroupForm({...groupForm, group_type: e.target.value})} className="w-full p-2 bg-background border border-border/50 rounded-lg">
                  <option value="household">Household</option>
                  <option value="roommates">Roommates</option>
                  <option value="community">Community</option>
                  <option value="business">Business</option>
                </select>
                <select value={groupForm.split_method} onChange={e => setGroupForm({...groupForm, split_method: e.target.value})} className="w-full p-2 bg-background border border-border/50 rounded-lg">
                  <option value="equal">Split Equally</option>
                  <option value="percentage">By Percentage</option>
                </select>
                <textarea placeholder="Description (optional)" value={groupForm.description} onChange={e => setGroupForm({...groupForm, description: e.target.value})} className="w-full p-2 bg-background border border-border/50 rounded-lg" rows={2} />
              </div>
              <div className="flex gap-2 mt-6">
                <button onClick={() => setShowAddGroup(false)} className="flex-1 py-2 bg-muted rounded-lg">Cancel</button>
                <button onClick={createGroup} className="flex-1 py-2 bg-emerald-500 text-white rounded-lg">Create Group</button>
              </div>
            </motion.div>
          </motion.div>
        )}
      </AnimatePresence>

      {/* Add Beneficiary Modal */}
      <AnimatePresence>
        {showAddBeneficiary && (
          <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }} className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
            <motion.div initial={{ scale: 0.9 }} animate={{ scale: 1 }} exit={{ scale: 0.9 }} className="bg-card border border-border/50 rounded-xl p-6 max-w-md w-full">
              <h3 className="text-lg font-semibold mb-4">Add Trusted Beneficiary</h3>
              <div className="space-y-4">
                <input placeholder="Nickname (e.g., Home, Office)" value={beneficiaryForm.nickname} onChange={e => setBeneficiaryForm({...beneficiaryForm, nickname: e.target.value})} className="w-full p-2 bg-background border border-border/50 rounded-lg" />
                <input placeholder="Meter Number" value={beneficiaryForm.meter_number} onChange={e => setBeneficiaryForm({...beneficiaryForm, meter_number: e.target.value})} className="w-full p-2 bg-background border border-border/50 rounded-lg" />
                <select value={beneficiaryForm.provider_code} onChange={e => setBeneficiaryForm({...beneficiaryForm, provider_code: e.target.value})} className="w-full p-2 bg-background border border-border/50 rounded-lg">
                  <option value="ESCOM">ESCOM</option>
                  <option value="LLWB">Lilongwe Water Board</option>
                </select>
              </div>
              <div className="flex gap-2 mt-6">
                <button onClick={() => setShowAddBeneficiary(false)} className="flex-1 py-2 bg-muted rounded-lg">Cancel</button>
                <button onClick={addBeneficiary} className="flex-1 py-2 bg-emerald-500 text-white rounded-lg">Add Beneficiary</button>
              </div>
            </motion.div>
          </motion.div>
        )}
      </AnimatePresence>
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
                <Route path="/meters" element={<ProtectedRoute><Layout><MeterDashboard /></Layout></ProtectedRoute>} />
                <Route path="/subscriptions" element={<ProtectedRoute><Layout><SubscriptionDashboard /></Layout></ProtectedRoute>} />
                <Route path="/monitoring" element={<ProtectedRoute><Layout><RealTimeMonitoringDashboard /></Layout></ProtectedRoute>} />
                <Route path="/organization" element={<ProtectedRoute><Layout><OrganizationDashboard /></Layout></ProtectedRoute>} />
                <Route path="/smart" element={<ProtectedRoute><Layout><SmartAutomationDashboard /></Layout></ProtectedRoute>} />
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
