import React, { useState, useEffect, createContext, useContext } from "react";
import "@/App.css";
import { BrowserRouter, Routes, Route, Navigate, useNavigate, useLocation } from "react-router-dom";
import axios from "axios";
import { motion, AnimatePresence } from "framer-motion";
import { Toaster, toast } from "sonner";
import {
  Zap, Droplets, Home, History, Wallet, User, LogOut, Share2, Copy,
  MapPin, Phone, Mail, ChevronRight, Plus, Trash2, Check, X, Loader2,
  CreditCard, RefreshCw, Settings, Menu, ArrowLeft, Send, Tv, Monitor
} from "lucide-react";

const BACKEND_URL = process.env.REACT_APP_BACKEND_URL;
const API = `${BACKEND_URL}/api`;

// Create axios instance with auth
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
  
  if (!user) {
    return <Navigate to="/login" replace />;
  }
  
  return children;
};

// Page transition wrapper
const PageTransition = ({ children }) => (
  <motion.div
    initial={{ opacity: 0, y: 20 }}
    animate={{ opacity: 1, y: 0 }}
    exit={{ opacity: 0, y: -20 }}
    transition={{ duration: 0.3 }}
  >
    {children}
  </motion.div>
);

// ===================== LOGIN PAGE =====================
const LoginPage = () => {
  const [phone, setPhone] = useState("");
  const [otp, setOtp] = useState(["", "", "", "", "", ""]);
  const [step, setStep] = useState(1);
  const [loading, setLoading] = useState(false);
  const [devOtp, setDevOtp] = useState(null);
  const { login } = useAuth();
  const navigate = useNavigate();

  const handleSendOtp = async (e) => {
    e.preventDefault();
    if (!phone || phone.length < 9) {
      toast.error("Please enter a valid phone number");
      return;
    }
    
    setLoading(true);
    try {
      const response = await axios.post(`${API}/auth/send-otp`, { phone });
      toast.success("OTP sent successfully!");
      if (response.data.dev_otp) {
        setDevOtp(response.data.dev_otp);
      }
      setStep(2);
    } catch (error) {
      toast.error(error.response?.data?.detail || "Failed to send OTP");
    } finally {
      setLoading(false);
    }
  };

  const handleOtpChange = (index, value) => {
    if (value.length > 1) return;
    const newOtp = [...otp];
    newOtp[index] = value;
    setOtp(newOtp);
    
    if (value && index < 5) {
      const nextInput = document.getElementById(`otp-${index + 1}`);
      nextInput?.focus();
    }
  };

  const handleOtpKeyDown = (index, e) => {
    if (e.key === "Backspace" && !otp[index] && index > 0) {
      const prevInput = document.getElementById(`otp-${index - 1}`);
      prevInput?.focus();
    }
  };

  const handleVerifyOtp = async (e) => {
    e.preventDefault();
    const code = otp.join("");
    if (code.length !== 6) {
      toast.error("Please enter the complete OTP");
      return;
    }

    setLoading(true);
    try {
      const response = await axios.post(`${API}/auth/verify-otp`, { phone, code });
      login(response.data.access_token, response.data.user);
      toast.success("Login successful!");
      navigate("/");
    } catch (error) {
      toast.error(error.response?.data?.detail || "Invalid OTP");
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="min-h-screen flex items-center justify-center bg-background p-4">
      <div className="absolute inset-0 gradient-primary opacity-50" />
      
      <motion.div
        initial={{ opacity: 0, scale: 0.95 }}
        animate={{ opacity: 1, scale: 1 }}
        className="w-full max-w-md relative z-10"
      >
        <div className="text-center mb-8">
          <div className="w-16 h-16 bg-primary/20 rounded-2xl flex items-center justify-center mx-auto mb-4">
            <Zap className="w-8 h-8 text-primary" />
          </div>
          <h1 className="text-3xl font-bold text-foreground">My Utilities</h1>
          <p className="text-muted-foreground mt-2">Buy electricity & water tokens</p>
        </div>

        <div className="bg-card border border-border/50 rounded-2xl p-6 shadow-xl" data-testid="login-card">
          {step === 1 ? (
            <form onSubmit={handleSendOtp}>
              <h2 className="text-xl font-semibold mb-6">Enter your phone number</h2>
              
              <div className="relative mb-6">
                <Phone className="absolute left-4 top-1/2 -translate-y-1/2 w-5 h-5 text-muted-foreground" />
                <input
                  type="tel"
                  value={phone}
                  onChange={(e) => setPhone(e.target.value.replace(/\D/g, ""))}
                  placeholder="0991234567"
                  className="w-full pl-12 pr-4 py-4 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all text-lg"
                  data-testid="phone-input"
                />
              </div>
              
              <button
                type="submit"
                disabled={loading}
                className="w-full py-4 bg-primary text-white rounded-xl font-semibold hover:bg-primary/90 transition-all disabled:opacity-50 flex items-center justify-center gap-2"
                data-testid="send-otp-btn"
              >
                {loading ? <Loader2 className="w-5 h-5 animate-spin" /> : "Continue"}
              </button>
            </form>
          ) : (
            <form onSubmit={handleVerifyOtp}>
              <button
                type="button"
                onClick={() => setStep(1)}
                className="flex items-center gap-2 text-muted-foreground hover:text-foreground mb-4"
              >
                <ArrowLeft className="w-4 h-4" /> Back
              </button>
              
              <h2 className="text-xl font-semibold mb-2">Verify OTP</h2>
              <p className="text-muted-foreground mb-6">Enter the code sent to {phone}</p>
              
              {devOtp && (
                <div className="mb-4 p-3 bg-primary/10 border border-primary/30 rounded-lg text-center">
                  <p className="text-sm text-muted-foreground">Demo OTP:</p>
                  <p className="text-2xl font-mono text-primary font-bold">{devOtp}</p>
                </div>
              )}
              
              <div className="flex gap-2 justify-center mb-6">
                {otp.map((digit, index) => (
                  <input
                    key={index}
                    id={`otp-${index}`}
                    type="text"
                    inputMode="numeric"
                    maxLength={1}
                    value={digit}
                    onChange={(e) => handleOtpChange(index, e.target.value)}
                    onKeyDown={(e) => handleOtpKeyDown(index, e)}
                    className="w-12 h-14 text-center text-2xl font-mono bg-input/50 border border-border rounded-lg focus:border-primary focus:ring-1 focus:ring-primary transition-all"
                    data-testid={`otp-input-${index}`}
                  />
                ))}
              </div>
              
              <button
                type="submit"
                disabled={loading}
                className="w-full py-4 bg-primary text-white rounded-xl font-semibold hover:bg-primary/90 transition-all disabled:opacity-50 flex items-center justify-center gap-2"
                data-testid="verify-otp-btn"
              >
                {loading ? <Loader2 className="w-5 h-5 animate-spin" /> : "Verify & Login"}
              </button>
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
    { path: "/history", icon: History, label: "History" },
    { path: "/accounts", icon: Wallet, label: "Accounts" },
    { path: "/profile", icon: User, label: "Profile" },
  ];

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

        <nav className="flex-1 p-4 space-y-1">
          {navItems.map((item) => (
            <button
              key={item.path}
              onClick={() => navigate(item.path)}
              className={`nav-link w-full ${location.pathname === item.path ? "active" : ""}`}
              data-testid={`nav-${item.label.toLowerCase().replace(" ", "-")}`}
            >
              <item.icon className="w-5 h-5" />
              {item.label}
            </button>
          ))}
        </nav>

        <div className="p-4 border-t border-border/50">
          <div className="flex items-center gap-3 mb-4">
            <div className="w-10 h-10 bg-secondary rounded-full flex items-center justify-center">
              <User className="w-5 h-5 text-muted-foreground" />
            </div>
            <div className="flex-1 min-w-0">
              <p className="text-sm font-medium truncate">{user?.full_name || "User"}</p>
              <p className="text-xs text-muted-foreground truncate">{user?.phone}</p>
            </div>
          </div>
          <button
            onClick={logout}
            className="w-full flex items-center gap-2 px-4 py-2 text-muted-foreground hover:text-red-500 hover:bg-red-500/10 rounded-lg transition-all"
            data-testid="logout-btn"
          >
            <LogOut className="w-4 h-4" />
            Logout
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
        <button
          onClick={() => setMobileMenuOpen(!mobileMenuOpen)}
          className="p-2 hover:bg-muted rounded-lg"
        >
          <Menu className="w-6 h-6" />
        </button>
      </header>

      {/* Mobile Menu */}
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
              initial={{ x: "100%" }}
              animate={{ x: 0 }}
              exit={{ x: "100%" }}
              transition={{ type: "spring", damping: 25 }}
              className="absolute right-0 top-0 bottom-0 w-64 bg-card border-l border-border/50"
              onClick={(e) => e.stopPropagation()}
            >
              <div className="p-4 border-b border-border/50">
                <p className="font-medium">{user?.full_name || "User"}</p>
                <p className="text-sm text-muted-foreground">{user?.phone}</p>
              </div>
              <nav className="p-4 space-y-1">
                {navItems.map((item) => (
                  <button
                    key={item.path}
                    onClick={() => {
                      navigate(item.path);
                      setMobileMenuOpen(false);
                    }}
                    className={`nav-link w-full ${location.pathname === item.path ? "active" : ""}`}
                  >
                    <item.icon className="w-5 h-5" />
                    {item.label}
                  </button>
                ))}
              </nav>
              <div className="absolute bottom-0 left-0 right-0 p-4 border-t border-border/50">
                <button
                  onClick={logout}
                  className="w-full flex items-center gap-2 px-4 py-2 text-red-500 hover:bg-red-500/10 rounded-lg"
                >
                  <LogOut className="w-4 h-4" />
                  Logout
                </button>
              </div>
            </motion.div>
          </motion.div>
        )}
      </AnimatePresence>

      {/* Mobile Bottom Nav */}
      <nav className="md:hidden mobile-nav">
        <div className="flex items-center justify-around py-2">
          {navItems.slice(0, 4).map((item) => (
            <button
              key={item.path}
              onClick={() => navigate(item.path)}
              className={`flex flex-col items-center gap-1 p-2 rounded-lg transition-all ${
                location.pathname === item.path ? "text-primary" : "text-muted-foreground"
              }`}
            >
              <item.icon className="w-5 h-5" />
              <span className="text-xs">{item.label}</span>
            </button>
          ))}
        </div>
      </nav>

      {/* Main Content */}
      <main className="md:ml-64 pt-16 md:pt-0 pb-20 md:pb-0 min-h-screen">
        <div className="p-4 md:p-8">
          {children}
        </div>
      </main>
    </div>
  );
};

// ===================== DASHBOARD =====================
const Dashboard = () => {
  const { user } = useAuth();
  const navigate = useNavigate();
  const [stats, setStats] = useState(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    fetchStats();
  }, []);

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
    { icon: Zap, label: "Electricity", color: "bg-yellow-500", path: "/buy?provider=ESCOM" },
    { icon: Droplets, label: "Water", color: "bg-cyan-500", path: "/buy?provider=LWB" },
    { icon: Tv, label: "DStv", color: "bg-blue-600", path: "/buy?provider=DSTV" },
    { icon: Monitor, label: "GOtv", color: "bg-green-600", path: "/buy?provider=GOTV" },
  ];

  if (loading) {
    return (
      <PageTransition>
        <div className="space-y-6">
          <div className="h-8 w-48 loading-shimmer rounded" />
          <div className="bento-grid">
            <div className="bento-large h-64 loading-shimmer rounded-xl" />
            <div className="h-32 loading-shimmer rounded-xl" />
            <div className="h-32 loading-shimmer rounded-xl" />
          </div>
        </div>
      </PageTransition>
    );
  }

  return (
    <PageTransition>
      <div className="space-y-6">
        <div>
          <h1 className="text-2xl font-bold">Welcome back{user?.full_name ? `, ${user.full_name.split(" ")[0]}` : ""}!</h1>
          <p className="text-muted-foreground">Manage your utility tokens</p>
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
                <p className="text-sm text-muted-foreground mt-1">
                  {stats.expiring_subscriptions.length === 1 
                    ? "You have a subscription expiring soon"
                    : `You have ${stats.expiring_subscriptions.length} subscriptions expiring soon`}
                </p>
                <div className="mt-3 space-y-2">
                  {stats.expiring_subscriptions.map((sub, idx) => (
                    <div key={idx} className="flex items-center justify-between text-sm">
                      <span className="flex items-center gap-2">
                        <Tv className="w-4 h-4 text-blue-500" />
                        {sub.provider_code} - {sub.account_number}
                      </span>
                      <span className={`font-medium ${sub.days_left <= 1 ? "text-red-500" : "text-orange-500"}`}>
                        {sub.days_left === 0 ? "Expires today!" : sub.days_left === 1 ? "1 day left" : `${sub.days_left} days left`}
                      </span>
                    </div>
                  ))}
                </div>
                <button
                  onClick={() => navigate("/buy?provider=DSTV")}
                  className="mt-3 px-4 py-2 bg-orange-500 text-white rounded-lg text-sm font-medium hover:bg-orange-600 transition-all"
                >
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
              <h2 className="text-4xl font-bold balance-display mb-4">
                MWK {(stats?.total_spent || 0).toLocaleString()}
              </h2>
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
            <div
              key={idx}
              onClick={() => navigate(action.path)}
              className="quick-action"
              data-testid={`quick-action-${action.label.toLowerCase()}`}
            >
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
            <button
              onClick={() => navigate("/history")}
              className="text-sm text-primary hover:underline flex items-center gap-1"
            >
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
              <button
                onClick={() => navigate("/buy")}
                className="mt-2 text-primary hover:underline"
              >
                Buy your first token
              </button>
            </div>
          )}
        </div>
      </div>
    </PageTransition>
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
  const [formData, setFormData] = useState({
    account_number: "",
    amount: "",
    location: null,
    useGPS: false,
    package: null,
  });
  const [transaction, setTransaction] = useState(null);
  const navigate = useNavigate();

  useEffect(() => {
    fetchData();
  }, []);

  const fetchData = async () => {
    try {
      const [providersRes, accountsRes] = await Promise.all([
        api.get("/providers"),
        api.get("/accounts"),
      ]);
      setProviders(providersRes.data);
      setSavedAccounts(accountsRes.data);
      
      const params = new URLSearchParams(window.location.search);
      const providerCode = params.get("provider");
      if (providerCode) {
        const provider = providersRes.data.find((p) => p.code === providerCode);
        if (provider) {
          setSelectedProvider(provider);
          setStep(2);
        }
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
          const { latitude, longitude } = position.coords;
          // Find nearest location from provider
          if (selectedProvider?.locations && selectedProvider.locations.length > 0) {
            let nearest = selectedProvider.locations[0];
            let minDist = Infinity;
            
            selectedProvider.locations.forEach((loc) => {
              const dist = Math.sqrt(
                Math.pow(latitude - loc.latitude, 2) + Math.pow(longitude - loc.longitude, 2)
              );
              if (dist < minDist) {
                minDist = dist;
                nearest = loc;
              }
            });
            
            setFormData((prev) => ({ ...prev, location: nearest, useGPS: true }));
            toast.success(`Location detected: ${nearest.name}`);
          }
        },
        (error) => {
          toast.error("Could not get your location");
        }
      );
    } else {
      toast.error("Geolocation not supported");
    }
  };

  const handleSelectPackage = (pkg) => {
    setFormData((prev) => ({ ...prev, package: pkg, amount: pkg.price.toString() }));
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    if (!formData.account_number || !formData.amount) {
      toast.error("Please fill all required fields");
      return;
    }

    if (selectedProvider?.type === "tv" && !formData.package) {
      toast.error("Please select a package");
      return;
    }

    setStep(3);
  };

  const handleConfirmPayment = async () => {
    setProcessing(true);
    try {
      // Create transaction
      const txRes = await api.post("/transactions", {
        provider_code: selectedProvider.code,
        account_number: formData.account_number,
        amount: parseFloat(formData.amount),
        location: formData.location,
        package_name: formData.package?.name || null,
      });

      // Initiate payment
      const payRes = await api.post(`/payments/initiate?transaction_id=${txRes.data.id}`);
      
      if (payRes.data.payment_url) {
        // Redirect to PayChangu checkout
        toast.success("Redirecting to payment...");
        window.location.href = payRes.data.payment_url;
      } else if (payRes.data.success && payRes.data.transaction) {
        // Demo mode - instant success
        setTransaction(payRes.data.transaction);
        setStep(4);
        toast.success("Payment successful!");
      } else {
        toast.error("Payment initiation failed");
      }
    } catch (error) {
      toast.error(error.response?.data?.detail || "Payment failed");
      setProcessing(false);
    }
  };

  const selectSavedAccount = (account) => {
    setFormData((prev) => ({
      ...prev,
      account_number: account.account_number,
      location: account.location,
    }));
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

  const getAccountLabel = (provider) => {
    if (provider?.account_label) return provider.account_label;
    if (provider?.type === "tv") return "Smart Card / IUC Number";
    return "Meter Number";
  };

  if (loading) {
    return (
      <PageTransition>
        <div className="space-y-6">
          <div className="h-8 w-48 loading-shimmer rounded" />
          <div className="grid grid-cols-2 gap-4">
            {[1, 2, 3, 4].map((i) => (
              <div key={i} className="h-32 loading-shimmer rounded-xl" />
            ))}
          </div>
        </div>
      </PageTransition>
    );
  }

  return (
    <PageTransition>
      <div className="max-w-2xl mx-auto">
        {/* Progress Steps */}
        <div className="flex items-center gap-2 mb-8">
          {["Provider", "Details", "Confirm", "Done"].map((label, idx) => (
            <React.Fragment key={idx}>
              <div className={`flex items-center gap-2 ${step > idx ? "text-primary" : "text-muted-foreground"}`}>
                <div className={`w-8 h-8 rounded-full flex items-center justify-center text-sm font-medium ${
                  step > idx ? "bg-primary text-white" : step === idx + 1 ? "bg-primary/20 text-primary" : "bg-muted"
                }`}>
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
            
            {/* Group by type */}
            <div className="space-y-6">
              {/* Electricity */}
              <div>
                <h3 className="text-sm font-medium text-muted-foreground mb-3 flex items-center gap-2">
                  <Zap className="w-4 h-4 text-yellow-500" /> Electricity
                </h3>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                  {providers.filter(p => p.type === "electricity").map((provider) => (
                    <button
                      key={provider.code}
                      onClick={() => {
                        setSelectedProvider(provider);
                        setFormData(prev => ({ ...prev, package: null, amount: "" }));
                        setStep(2);
                      }}
                      className="provider-card electricity p-6 bg-card border border-border/50 rounded-xl text-left hover:border-primary/50 transition-all"
                      data-testid={`provider-${provider.code}`}
                    >
                      <div className="w-12 h-12 rounded-xl flex items-center justify-center mb-4 bg-yellow-500/20">
                        <Zap className="w-6 h-6 text-yellow-500" />
                      </div>
                      <h3 className="font-semibold mb-1">{provider.code}</h3>
                      <p className="text-sm text-muted-foreground line-clamp-2">{provider.name}</p>
                    </button>
                  ))}
                </div>
              </div>

              {/* Water */}
              <div>
                <h3 className="text-sm font-medium text-muted-foreground mb-3 flex items-center gap-2">
                  <Droplets className="w-4 h-4 text-cyan-500" /> Water
                </h3>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                  {providers.filter(p => p.type === "water").map((provider) => (
                    <button
                      key={provider.code}
                      onClick={() => {
                        setSelectedProvider(provider);
                        setFormData(prev => ({ ...prev, package: null, amount: "" }));
                        setStep(2);
                      }}
                      className="provider-card water p-6 bg-card border border-border/50 rounded-xl text-left hover:border-primary/50 transition-all"
                      data-testid={`provider-${provider.code}`}
                    >
                      <div className="w-12 h-12 rounded-xl flex items-center justify-center mb-4 bg-cyan-500/20">
                        <Droplets className="w-6 h-6 text-cyan-500" />
                      </div>
                      <h3 className="font-semibold mb-1">{provider.code}</h3>
                      <p className="text-sm text-muted-foreground line-clamp-2">{provider.name}</p>
                    </button>
                  ))}
                </div>
              </div>

              {/* TV Services */}
              <div>
                <h3 className="text-sm font-medium text-muted-foreground mb-3 flex items-center gap-2">
                  <Tv className="w-4 h-4 text-blue-500" /> TV Subscriptions
                </h3>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                  {providers.filter(p => p.type === "tv").map((provider) => (
                    <button
                      key={provider.code}
                      onClick={() => {
                        setSelectedProvider(provider);
                        setFormData(prev => ({ ...prev, package: null, amount: "" }));
                        setStep(2);
                      }}
                      className="provider-card p-6 bg-card border border-border/50 rounded-xl text-left hover:border-blue-500/50 transition-all relative overflow-hidden"
                      data-testid={`provider-${provider.code}`}
                    >
                      <div className="absolute inset-0 bg-gradient-to-br from-blue-500/5 to-transparent" />
                      <div className="relative z-10">
                        <div className="w-12 h-12 rounded-xl flex items-center justify-center mb-4 bg-blue-500/20">
                          <Tv className="w-6 h-6 text-blue-500" />
                        </div>
                        <h3 className="font-semibold mb-1">{provider.code}</h3>
                        <p className="text-sm text-muted-foreground line-clamp-2">{provider.name}</p>
                        {provider.packages && (
                          <p className="text-xs text-blue-400 mt-2">{provider.packages.length} packages available</p>
                        )}
                      </div>
                    </button>
                  ))}
                </div>
              </div>
            </div>
          </div>
        )}

        {/* Step 2: Enter Details */}
        {step === 2 && selectedProvider && (
          <div className="space-y-6">
            <button
              onClick={() => {
                setStep(1);
                setSelectedProvider(null);
                setFormData({ account_number: "", amount: "", location: null, useGPS: false, package: null });
              }}
              className="flex items-center gap-2 text-muted-foreground hover:text-foreground"
            >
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
                <h3 className="text-sm font-medium text-muted-foreground mb-2">Saved {selectedProvider.type === "tv" ? "Accounts" : "Meters"}</h3>
                <div className="flex flex-wrap gap-2">
                  {savedAccounts
                    .filter((a) => a.provider_code === selectedProvider.code)
                    .map((account) => (
                      <button
                        key={account.id}
                        onClick={() => selectSavedAccount(account)}
                        className={`px-4 py-2 rounded-lg border text-sm transition-all ${
                          formData.account_number === account.account_number
                            ? "bg-primary/20 border-primary text-primary"
                            : "bg-card border-border hover:border-primary/50"
                        }`}
                      >
                        {account.nickname || account.account_number}
                      </button>
                    ))}
                </div>
              </div>
            )}

            <form onSubmit={handleSubmit} className="space-y-4">
              <div>
                <label className="block text-sm font-medium mb-2">{getAccountLabel(selectedProvider)}</label>
                <input
                  type="text"
                  value={formData.account_number}
                  onChange={(e) => setFormData((prev) => ({ ...prev, account_number: e.target.value }))}
                  placeholder={`Enter ${getAccountLabel(selectedProvider).toLowerCase()}`}
                  className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all"
                  data-testid="meter-input"
                />
              </div>

              {/* Package Selection for TV */}
              {selectedProvider.type === "tv" && selectedProvider.packages && (
                <div>
                  <label className="block text-sm font-medium mb-2">Select Package</label>
                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                    {selectedProvider.packages.map((pkg) => (
                      <button
                        key={pkg.code}
                        type="button"
                        onClick={() => handleSelectPackage(pkg)}
                        className={`p-4 rounded-xl border text-left transition-all ${
                          formData.package?.code === pkg.code
                            ? "bg-blue-500/20 border-blue-500 text-blue-400"
                            : "bg-card border-border hover:border-blue-500/50"
                        }`}
                        data-testid={`package-${pkg.code}`}
                      >
                        <p className="font-medium">{pkg.name}</p>
                        <p className="text-lg font-bold mt-1">MWK {pkg.price.toLocaleString()}</p>
                      </button>
                    ))}
                  </div>
                </div>
              )}

              {/* Amount for non-TV providers */}
              {selectedProvider.type !== "tv" && (
                <div>
                  <label className="block text-sm font-medium mb-2">Amount (MWK)</label>
                  <input
                    type="number"
                    value={formData.amount}
                    onChange={(e) => setFormData((prev) => ({ ...prev, amount: e.target.value }))}
                    placeholder="Enter amount"
                    min="100"
                    step="100"
                    className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all"
                    data-testid="amount-input"
                  />
                  <div className="flex flex-wrap gap-2 mt-2">
                    {[1000, 2000, 5000, 10000].map((amt) => (
                      <button
                        key={amt}
                        type="button"
                        onClick={() => setFormData((prev) => ({ ...prev, amount: amt.toString() }))}
                        className="px-3 py-1 text-sm bg-muted rounded-lg hover:bg-muted/80 transition-all"
                      >
                        MWK {amt.toLocaleString()}
                      </button>
                    ))}
                  </div>
                </div>
              )}

              {/* Location for utilities (not TV) */}
              {selectedProvider.type !== "tv" && selectedProvider.locations && selectedProvider.locations.length > 0 && (
                <div>
                  <label className="block text-sm font-medium mb-2">Location</label>
                  <div className="flex gap-2 mb-2">
                    <button
                      type="button"
                      onClick={handleGetLocation}
                      className="flex items-center gap-2 px-4 py-2 bg-muted rounded-lg hover:bg-muted/80 transition-all"
                    >
                      <MapPin className="w-4 h-4" />
                      Detect Location
                    </button>
                  </div>
                  <select
                    value={formData.location?.code || ""}
                    onChange={(e) => {
                      const loc = selectedProvider.locations.find((l) => l.code === e.target.value);
                      setFormData((prev) => ({ ...prev, location: loc, useGPS: false }));
                    }}
                    className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all"
                    data-testid="location-select"
                  >
                    <option value="">Select location manually</option>
                    {selectedProvider.locations.map((loc) => (
                      <option key={loc.code} value={loc.code}>{loc.name}</option>
                    ))}
                  </select>
                  {formData.location && (
                    <p className="text-sm text-emerald-500 mt-2 flex items-center gap-1">
                      <MapPin className="w-4 h-4" />
                      {formData.useGPS ? "GPS: " : ""}{formData.location.name}
                    </p>
                  )}
                </div>
              )}

              <button
                type="submit"
                className="w-full py-4 bg-primary text-white rounded-xl font-semibold hover:bg-primary/90 transition-all"
                data-testid="continue-btn"
              >
                Continue
              </button>
            </form>
          </div>
        )}

        {/* Step 3: Confirmation */}
        {step === 3 && (
          <div className="space-y-6">
            <button
              onClick={() => setStep(2)}
              className="flex items-center gap-2 text-muted-foreground hover:text-foreground"
            >
              <ArrowLeft className="w-4 h-4" /> Back
            </button>

            <h2 className="text-xl font-semibold">Confirm Purchase</h2>

            <div className="bg-card border border-border/50 rounded-2xl p-6 space-y-4">
              <div className="flex justify-between items-center pb-4 border-b border-border/50">
                <span className="text-muted-foreground">Provider</span>
                <span className="font-medium">{selectedProvider.code}</span>
              </div>
              <div className="flex justify-between items-center pb-4 border-b border-border/50">
                <span className="text-muted-foreground">{getAccountLabel(selectedProvider)}</span>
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

            <button
              onClick={handleConfirmPayment}
              disabled={processing}
              className="w-full py-4 bg-primary text-white rounded-xl font-semibold hover:bg-primary/90 transition-all disabled:opacity-50 flex items-center justify-center gap-2"
              data-testid="confirm-payment-btn"
            >
              {processing ? (
                <>
                  <Loader2 className="w-5 h-5 animate-spin" />
                  Processing...
                </>
              ) : (
                <>
                  <CreditCard className="w-5 h-5" />
                  Pay Now
                </>
              )}
            </button>
          </div>
        )}

        {/* Step 4: Success */}
        {step === 4 && transaction && (
          <div className="text-center space-y-6">
            <div className="w-20 h-20 bg-emerald-500/20 rounded-full flex items-center justify-center mx-auto">
              <Check className="w-10 h-10 text-emerald-500" />
            </div>

            <div>
              <h2 className="text-2xl font-bold mb-2">Payment Successful!</h2>
              <p className="text-muted-foreground">
                {selectedProvider?.type === "tv" ? "Your subscription has been renewed" : "Your token has been generated"}
              </p>
            </div>

            <div className="token-card rounded-2xl p-6 space-y-4">
              <div className="text-center">
                <p className="text-sm text-muted-foreground mb-2">
                  {selectedProvider?.type === "tv" ? "Confirmation Code" : "Your Token"}
                </p>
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

            <div className="flex gap-3">
              <button
                onClick={() => {
                  navigator.clipboard.writeText(transaction.token);
                  toast.success("Token copied to clipboard!");
                }}
                className="flex-1 py-3 bg-muted rounded-xl font-medium hover:bg-muted/80 transition-all flex items-center justify-center gap-2"
                data-testid="copy-token-btn"
              >
                <Copy className="w-4 h-4" />
                Copy
              </button>
              <button
                onClick={() => navigate(`/history?share=${transaction.id}`)}
                className="flex-1 py-3 bg-primary text-white rounded-xl font-medium hover:bg-primary/90 transition-all flex items-center justify-center gap-2"
                data-testid="share-token-btn"
              >
                <Share2 className="w-4 h-4" />
                Share
              </button>
            </div>

            <button
              onClick={() => navigate("/")}
              className="text-primary hover:underline"
            >
              Back to Dashboard
            </button>
          </div>
        )}
      </div>
    </PageTransition>
  );
};

// ===================== PAYMENT CALLBACK PAGE =====================
const PaymentCallbackPage = () => {
  const [status, setStatus] = useState("checking");
  const [transaction, setTransaction] = useState(null);
  const navigate = useNavigate();
  const { user } = useAuth();

  useEffect(() => {
    checkPaymentStatus();
  }, []);

  const checkPaymentStatus = async () => {
    const params = new URLSearchParams(window.location.search);
    const txId = params.get("tx");
    const payStatus = params.get("status");
    
    console.log("Payment callback - txId:", txId, "status:", payStatus);
    
    if (!txId) {
      // No transaction ID, check if status indicates success
      if (payStatus === "successful" || payStatus === "success") {
        setStatus("success");
      } else {
        setStatus("error");
      }
      return;
    }

    try {
      // Use public status endpoint (no auth required)
      let attempts = 0;
      const maxAttempts = 10;
      
      const pollStatus = async () => {
        try {
          // Try public endpoint first (no auth required)
          const response = await axios.get(`${API}/transactions/status/${txId}`);
          const tx = response.data;
          
          console.log("Transaction status:", tx.status);
          
          if (tx.status === "success") {
            setTransaction(tx);
            setStatus("success");
            return true;
          } else if (tx.status === "failed") {
            setStatus("failed");
            return true;
          } else if (attempts >= maxAttempts) {
            // Check query param status as fallback
            if (payStatus === "successful" || payStatus === "success") {
              setTransaction(tx);
              setStatus("success");
            } else {
              setStatus("pending");
            }
            return true;
          }
          
          attempts++;
          return false;
        } catch (error) {
          console.log("Public endpoint error:", error.message);
          
          // If public endpoint fails, check URL status param
          if (attempts >= maxAttempts) {
            if (payStatus === "successful" || payStatus === "success") {
              setStatus("success");
            } else if (payStatus === "failed" || payStatus === "cancelled") {
              setStatus("failed");
            } else {
              setStatus("pending");
            }
            return true;
          }
          attempts++;
          return false;
        }
      };

      // Initial check
      const done = await pollStatus();
      if (!done) {
        // Poll every 2 seconds
        const interval = setInterval(async () => {
          const finished = await pollStatus();
          if (finished) {
            clearInterval(interval);
          }
        }, 2000);
        
        // Cleanup after 20 seconds
        setTimeout(() => {
          clearInterval(interval);
          // If still checking, use URL status
          if (status === "checking") {
            if (payStatus === "successful" || payStatus === "success") {
              setStatus("success");
            } else {
              setStatus("pending");
            }
          }
        }, 20000);
      }
    } catch (error) {
      console.error("Payment status check error:", error);
      // Check URL status param as last resort
      if (payStatus === "successful" || payStatus === "success") {
        setStatus("success");
      } else {
        setStatus("error");
      }
    }
  };

  const handleGoToDashboard = () => {
    if (user) {
      navigate("/");
    } else {
      navigate("/login");
    }
  };

  return (
    <div className="min-h-screen flex items-center justify-center p-4 bg-background">
      <motion.div
        initial={{ opacity: 0, y: 20 }}
        animate={{ opacity: 1, y: 0 }}
        className="w-full max-w-md text-center space-y-6"
      >
        {status === "checking" && (
          <>
            <Loader2 className="w-16 h-16 animate-spin text-primary mx-auto" />
            <h2 className="text-xl font-semibold text-foreground">Verifying Payment...</h2>
            <p className="text-muted-foreground">Please wait while we confirm your payment</p>
          </>
        )}

        {status === "success" && (
          <>
            <div className="w-20 h-20 bg-emerald-500/20 rounded-full flex items-center justify-center mx-auto">
              <Check className="w-10 h-10 text-emerald-500" />
            </div>
            <h2 className="text-2xl font-bold text-foreground">Payment Successful!</h2>
            {transaction?.token ? (
              <div className="token-card rounded-2xl p-6 space-y-4">
                <div className="text-center">
                  <p className="text-sm text-muted-foreground mb-2">Your Token</p>
                  <p className="token-value">{transaction.token}</p>
                </div>
                {transaction.token_units && (
                  <div className="flex justify-between text-sm">
                    <span className="text-muted-foreground">Units</span>
                    <span className="font-medium text-foreground">{transaction.token_units}</span>
                  </div>
                )}
                <div className="flex gap-3">
                  <button
                    onClick={() => {
                      navigator.clipboard.writeText(transaction.token);
                      toast.success("Token copied!");
                    }}
                    className="flex-1 py-3 bg-muted rounded-xl font-medium hover:bg-muted/80 flex items-center justify-center gap-2 text-foreground"
                  >
                    <Copy className="w-4 h-4" />
                    Copy
                  </button>
                  {user && (
                    <button
                      onClick={() => navigate(`/history?share=${transaction.id}`)}
                      className="flex-1 py-3 bg-primary text-white rounded-xl font-medium hover:bg-primary/90 flex items-center justify-center gap-2"
                    >
                      <Share2 className="w-4 h-4" />
                      Share
                    </button>
                  )}
                </div>
              </div>
            ) : (
              <p className="text-muted-foreground">Your payment was successful! Check your history for the token details.</p>
            )}
            <button
              onClick={handleGoToDashboard}
              className="px-6 py-3 bg-primary text-white rounded-xl font-medium hover:bg-primary/90"
            >
              {user ? "Go to Dashboard" : "Login to View Dashboard"}
            </button>
          </>
        )}

        {status === "failed" && (
          <>
            <div className="w-20 h-20 bg-red-500/20 rounded-full flex items-center justify-center mx-auto">
              <X className="w-10 h-10 text-red-500" />
            </div>
            <h2 className="text-2xl font-bold text-foreground">Payment Failed</h2>
            <p className="text-muted-foreground">Your payment could not be processed. Please try again.</p>
            <button
              onClick={() => user ? navigate("/buy") : navigate("/login")}
              className="px-6 py-3 bg-primary text-white rounded-xl font-medium hover:bg-primary/90"
            >
              {user ? "Try Again" : "Login & Try Again"}
            </button>
          </>
        )}

        {status === "pending" && (
          <>
            <div className="w-20 h-20 bg-yellow-500/20 rounded-full flex items-center justify-center mx-auto">
              <RefreshCw className="w-10 h-10 text-yellow-500" />
            </div>
            <h2 className="text-2xl font-bold text-foreground">Payment Pending</h2>
            <p className="text-muted-foreground">Your payment is being processed. Check your history for updates.</p>
            <button
              onClick={handleGoToDashboard}
              className="px-6 py-3 bg-primary text-white rounded-xl font-medium hover:bg-primary/90"
            >
              {user ? "View History" : "Login to View History"}
            </button>
          </>
        )}

        {status === "error" && (
          <>
            <div className="w-20 h-20 bg-red-500/20 rounded-full flex items-center justify-center mx-auto">
              <X className="w-10 h-10 text-red-500" />
            </div>
            <h2 className="text-2xl font-bold text-foreground">Something Went Wrong</h2>
            <p className="text-muted-foreground">We couldn't verify your payment status. Please check your transaction history.</p>
            <button
              onClick={handleGoToDashboard}
              className="px-6 py-3 bg-primary text-white rounded-xl font-medium hover:bg-primary/90"
            >
              {user ? "Go to Dashboard" : "Login"}
            </button>
          </>
        )}
      </motion.div>
    </div>
  );
};

// ===================== TRANSACTION ITEM =====================
const TransactionItem = ({ transaction, compact = false, onShare }) => {
  const statusColors = {
    pending: "status-pending",
    success: "status-success",
    failed: "status-failed",
  };

  const getIcon = () => {
    if (transaction.provider_code === "ESCOM") {
      return <Zap className="w-5 h-5 text-yellow-500" />;
    } else if (["DSTV", "GOTV"].includes(transaction.provider_code)) {
      return <Tv className="w-5 h-5 text-blue-500" />;
    } else {
      return <Droplets className="w-5 h-5 text-cyan-500" />;
    }
  };

  const getIconBg = () => {
    if (transaction.provider_code === "ESCOM") {
      return "bg-yellow-500/20";
    } else if (["DSTV", "GOTV"].includes(transaction.provider_code)) {
      return "bg-blue-500/20";
    } else {
      return "bg-cyan-500/20";
    }
  };

  return (
    <div className={`flex items-center gap-4 ${compact ? "py-3" : "p-4 bg-card border border-border/50 rounded-xl"}`}>
      <div className={`w-10 h-10 rounded-xl flex items-center justify-center ${getIconBg()}`}>
        {getIcon()}
      </div>
      <div className="flex-1 min-w-0">
        <p className="font-medium truncate">{transaction.provider_code}</p>
        <p className="text-sm text-muted-foreground truncate">{transaction.account_number}</p>
      </div>
      <div className="text-right">
        <p className="font-semibold">MWK {transaction.amount.toLocaleString()}</p>
        <span className={`inline-block px-2 py-0.5 text-xs rounded-full ${statusColors[transaction.status]}`}>
          {transaction.status}
        </span>
      </div>
      {onShare && transaction.token && (
        <button
          onClick={() => onShare(transaction)}
          className="p-2 hover:bg-muted rounded-lg transition-all"
        >
          <Share2 className="w-4 h-4" />
        </button>
      )}
    </div>
  );
};

// ===================== HISTORY PAGE =====================
const HistoryPage = () => {
  const [transactions, setTransactions] = useState([]);
  const [loading, setLoading] = useState(true);
  const [shareModal, setShareModal] = useState(null);

  useEffect(() => {
    fetchTransactions();
    
    const params = new URLSearchParams(window.location.search);
    const shareId = params.get("share");
    if (shareId) {
      // Will open share modal when transactions load
    }
  }, []);

  const fetchTransactions = async () => {
    try {
      const response = await api.get("/transactions");
      setTransactions(response.data);
      
      const params = new URLSearchParams(window.location.search);
      const shareId = params.get("share");
      if (shareId) {
        const tx = response.data.find((t) => t.id === shareId);
        if (tx) setShareModal(tx);
      }
    } catch (error) {
      toast.error("Failed to load transactions");
    } finally {
      setLoading(false);
    }
  };

  if (loading) {
    return (
      <PageTransition>
        <div className="space-y-4">
          <div className="h-8 w-48 loading-shimmer rounded" />
          {[1, 2, 3, 4, 5].map((i) => (
            <div key={i} className="h-20 loading-shimmer rounded-xl" />
          ))}
        </div>
      </PageTransition>
    );
  }

  return (
    <PageTransition>
      <div className="space-y-6">
        <h1 className="text-2xl font-bold">Transaction History</h1>

        {transactions.length > 0 ? (
          <div className="space-y-3">
            {transactions.map((tx) => (
              <TransactionItem
                key={tx.id}
                transaction={tx}
                onShare={(t) => setShareModal(t)}
              />
            ))}
          </div>
        ) : (
          <div className="text-center py-12">
            <History className="w-16 h-16 mx-auto mb-4 text-muted-foreground/50" />
            <p className="text-muted-foreground">No transactions yet</p>
          </div>
        )}

        {/* Share Modal */}
        <AnimatePresence>
          {shareModal && (
            <ShareModal
              transaction={shareModal}
              onClose={() => {
                setShareModal(null);
                window.history.replaceState({}, "", "/history");
              }}
            />
          )}
        </AnimatePresence>
      </div>
    </PageTransition>
  );
};

// ===================== SHARE MODAL =====================
const ShareModal = ({ transaction, onClose }) => {
  const [method, setMethod] = useState("sms");
  const [recipient, setRecipient] = useState("");
  const [loading, setLoading] = useState(false);

  const handleShare = async () => {
    if (!recipient) {
      toast.error(`Please enter ${method === "sms" ? "phone number" : "email address"}`);
      return;
    }

    setLoading(true);
    try {
      await api.post("/share-token", {
        transaction_id: transaction.id,
        method,
        recipient,
      });
      toast.success(`Token shared via ${method.toUpperCase()}!`);
      onClose();
    } catch (error) {
      toast.error(error.response?.data?.detail || "Failed to share token");
    } finally {
      setLoading(false);
    }
  };

  return (
    <motion.div
      initial={{ opacity: 0 }}
      animate={{ opacity: 1 }}
      exit={{ opacity: 0 }}
      className="modal-backdrop flex items-center justify-center p-4"
      onClick={onClose}
    >
      <motion.div
        initial={{ scale: 0.95, opacity: 0 }}
        animate={{ scale: 1, opacity: 1 }}
        exit={{ scale: 0.95, opacity: 0 }}
        className="bg-card border border-border/50 rounded-2xl w-full max-w-md p-6"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between mb-6">
          <h2 className="text-xl font-semibold">Share Token</h2>
          <button onClick={onClose} className="p-2 hover:bg-muted rounded-lg">
            <X className="w-5 h-5" />
          </button>
        </div>

        <div className="token-card rounded-xl p-4 mb-6">
          <p className="text-sm text-muted-foreground mb-2">Token</p>
          <p className="token-value text-lg">{transaction.token}</p>
        </div>

        <div className="flex gap-2 mb-4">
          <button
            onClick={() => setMethod("sms")}
            className={`flex-1 py-3 rounded-xl font-medium transition-all flex items-center justify-center gap-2 ${
              method === "sms" ? "bg-primary text-white" : "bg-muted hover:bg-muted/80"
            }`}
            data-testid="share-sms-btn"
          >
            <Phone className="w-4 h-4" />
            SMS
          </button>
          <button
            onClick={() => setMethod("email")}
            className={`flex-1 py-3 rounded-xl font-medium transition-all flex items-center justify-center gap-2 ${
              method === "email" ? "bg-primary text-white" : "bg-muted hover:bg-muted/80"
            }`}
            data-testid="share-email-btn"
          >
            <Mail className="w-4 h-4" />
            Email
          </button>
        </div>

        <div className="mb-6">
          <label className="block text-sm font-medium mb-2">
            {method === "sms" ? "Phone Number" : "Email Address"}
          </label>
          {method === "sms" ? (
            <div className="relative">
              <Phone className="absolute left-4 top-1/2 -translate-y-1/2 w-5 h-5 text-muted-foreground" />
              <input
                type="tel"
                value={recipient}
                onChange={(e) => setRecipient(e.target.value)}
                placeholder="0991234567"
                className="w-full pl-12 pr-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all"
                data-testid="share-phone-input"
              />
            </div>
          ) : (
            <div className="relative">
              <Mail className="absolute left-4 top-1/2 -translate-y-1/2 w-5 h-5 text-muted-foreground" />
              <input
                type="email"
                value={recipient}
                onChange={(e) => setRecipient(e.target.value)}
                placeholder="email@example.com"
                className="w-full pl-12 pr-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all"
                data-testid="share-email-input"
              />
            </div>
          )}
        </div>

        <button
          onClick={handleShare}
          disabled={loading}
          className="w-full py-4 bg-primary text-white rounded-xl font-semibold hover:bg-primary/90 transition-all disabled:opacity-50 flex items-center justify-center gap-2"
          data-testid="send-share-btn"
        >
          {loading ? (
            <Loader2 className="w-5 h-5 animate-spin" />
          ) : (
            <>
              <Send className="w-5 h-5" />
              Send Token
            </>
          )}
        </button>
      </motion.div>
    </motion.div>
  );
};

// ===================== SAVED ACCOUNTS PAGE =====================
const SavedAccountsPage = () => {
  const [accounts, setAccounts] = useState([]);
  const [providers, setProviders] = useState([]);
  const [loading, setLoading] = useState(true);
  const [showAddModal, setShowAddModal] = useState(false);

  useEffect(() => {
    fetchData();
  }, []);

  const fetchData = async () => {
    try {
      const [accountsRes, providersRes] = await Promise.all([
        api.get("/accounts"),
        api.get("/providers"),
      ]);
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

  const getProviderColor = (provider) => {
    if (!provider) return "bg-gray-500/20";
    if (provider.type === "electricity") return "bg-yellow-500/20";
    if (provider.type === "water") return "bg-cyan-500/20";
    if (provider.type === "tv") return "bg-blue-500/20";
    return "bg-gray-500/20";
  };

  if (loading) {
    return (
      <PageTransition>
        <div className="space-y-4">
          <div className="h-8 w-48 loading-shimmer rounded" />
          {[1, 2, 3].map((i) => (
            <div key={i} className="h-24 loading-shimmer rounded-xl" />
          ))}
        </div>
      </PageTransition>
    );
  }

  return (
    <PageTransition>
      <div className="space-y-6">
        <div className="flex items-center justify-between">
          <h1 className="text-2xl font-bold">Saved Accounts</h1>
          <button
            onClick={() => setShowAddModal(true)}
            className="flex items-center gap-2 px-4 py-2 bg-primary text-white rounded-xl hover:bg-primary/90 transition-all"
            data-testid="add-account-btn"
          >
            <Plus className="w-5 h-5" />
            Add Account
          </button>
        </div>

        {accounts.length > 0 ? (
          <div className="grid gap-4">
            {accounts.map((account) => {
              const provider = providers.find((p) => p.code === account.provider_code);
              return (
                <div
                  key={account.id}
                  className="flex items-center gap-4 p-4 bg-card border border-border/50 rounded-xl"
                >
                  <div className={`w-12 h-12 rounded-xl flex items-center justify-center ${getProviderColor(provider)}`}>
                    {getProviderIcon(provider)}
                  </div>
                  <div className="flex-1 min-w-0">
                    <p className="font-medium">{account.nickname || "Unnamed"}</p>
                    <p className="text-sm text-muted-foreground">{account.provider_code}</p>
                    <p className="text-sm font-mono text-muted-foreground">{account.account_number}</p>
                  </div>
                  {account.location && (
                    <div className="text-right text-sm">
                      <p className="flex items-center gap-1 text-muted-foreground">
                        <MapPin className="w-4 h-4" />
                        {account.location.name}
                      </p>
                    </div>
                  )}
                  <button
                    onClick={() => handleDelete(account.id)}
                    className="p-2 hover:bg-red-500/10 hover:text-red-500 rounded-lg transition-all"
                    data-testid={`delete-account-${account.id}`}
                  >
                    <Trash2 className="w-5 h-5" />
                  </button>
                </div>
              );
            })}
          </div>
        ) : (
          <div className="text-center py-12">
            <Wallet className="w-16 h-16 mx-auto mb-4 text-muted-foreground/50" />
            <p className="text-muted-foreground mb-4">No saved accounts yet</p>
            <button
              onClick={() => setShowAddModal(true)}
              className="text-primary hover:underline"
            >
              Add your first account
            </button>
          </div>
        )}

        {/* Add Account Modal */}
        <AnimatePresence>
          {showAddModal && (
            <AddAccountModal
              providers={providers}
              onClose={() => setShowAddModal(false)}
              onSuccess={(account) => {
                setAccounts((prev) => [...prev, account]);
                setShowAddModal(false);
              }}
            />
          )}
        </AnimatePresence>
      </div>
    </PageTransition>
  );
};

// ===================== ADD ACCOUNT MODAL =====================
const AddAccountModal = ({ providers, onClose, onSuccess }) => {
  const [formData, setFormData] = useState({
    provider_code: "",
    account_number: "",
    nickname: "",
    location: null,
  });
  const [loading, setLoading] = useState(false);

  const selectedProvider = providers.find((p) => p.code === formData.provider_code);

  const handleSubmit = async (e) => {
    e.preventDefault();
    if (!formData.provider_code || !formData.account_number) {
      toast.error("Please fill required fields");
      return;
    }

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
    <motion.div
      initial={{ opacity: 0 }}
      animate={{ opacity: 1 }}
      exit={{ opacity: 0 }}
      className="modal-backdrop flex items-center justify-center p-4"
      onClick={onClose}
    >
      <motion.div
        initial={{ scale: 0.95, opacity: 0 }}
        animate={{ scale: 1, opacity: 1 }}
        exit={{ scale: 0.95, opacity: 0 }}
        className="bg-card border border-border/50 rounded-2xl w-full max-w-md p-6"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-center justify-between mb-6">
          <h2 className="text-xl font-semibold">Add Account</h2>
          <button onClick={onClose} className="p-2 hover:bg-muted rounded-lg">
            <X className="w-5 h-5" />
          </button>
        </div>

        <form onSubmit={handleSubmit} className="space-y-4">
          <div>
            <label className="block text-sm font-medium mb-2">Provider</label>
            <select
              value={formData.provider_code}
              onChange={(e) => setFormData((prev) => ({ ...prev, provider_code: e.target.value, location: null }))}
              className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all"
              data-testid="add-provider-select"
            >
              <option value="">Select provider</option>
              {providers.map((p) => (
                <option key={p.code} value={p.code}>{p.code} - {p.name}</option>
              ))}
            </select>
          </div>

          <div>
            <label className="block text-sm font-medium mb-2">Meter Number</label>
            <input
              type="text"
              value={formData.account_number}
              onChange={(e) => setFormData((prev) => ({ ...prev, account_number: e.target.value }))}
              placeholder="Enter meter number"
              className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all"
              data-testid="add-meter-input"
            />
          </div>

          <div>
            <label className="block text-sm font-medium mb-2">Nickname (Optional)</label>
            <input
              type="text"
              value={formData.nickname}
              onChange={(e) => setFormData((prev) => ({ ...prev, nickname: e.target.value }))}
              placeholder="e.g., Home, Office"
              className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all"
              data-testid="add-nickname-input"
            />
          </div>

          {selectedProvider && (
            <div>
              <label className="block text-sm font-medium mb-2">Location (Optional)</label>
              <select
                value={formData.location?.code || ""}
                onChange={(e) => {
                  const loc = selectedProvider.locations.find((l) => l.code === e.target.value);
                  setFormData((prev) => ({ ...prev, location: loc || null }));
                }}
                className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all"
                data-testid="add-location-select"
              >
                <option value="">Select location</option>
                {selectedProvider.locations.map((loc) => (
                  <option key={loc.code} value={loc.code}>{loc.name}</option>
                ))}
              </select>
            </div>
          )}

          <button
            type="submit"
            disabled={loading}
            className="w-full py-4 bg-primary text-white rounded-xl font-semibold hover:bg-primary/90 transition-all disabled:opacity-50 flex items-center justify-center gap-2"
            data-testid="save-account-btn"
          >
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
  const [formData, setFormData] = useState({
    full_name: user?.full_name || "",
    email: user?.email || "",
  });
  const [loading, setLoading] = useState(false);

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

  return (
    <PageTransition>
      <div className="max-w-lg mx-auto space-y-6">
        <h1 className="text-2xl font-bold">Profile</h1>

        <div className="bg-card border border-border/50 rounded-2xl p-6">
          <div className="flex items-center gap-4 mb-6 pb-6 border-b border-border/50">
            <div className="w-16 h-16 bg-primary/20 rounded-full flex items-center justify-center">
              <User className="w-8 h-8 text-primary" />
            </div>
            <div>
              <p className="font-semibold text-lg">{user?.full_name || "User"}</p>
              <p className="text-muted-foreground">{user?.phone}</p>
            </div>
          </div>

          <form onSubmit={handleSubmit} className="space-y-4">
            <div>
              <label className="block text-sm font-medium mb-2">Full Name</label>
              <input
                type="text"
                value={formData.full_name}
                onChange={(e) => setFormData((prev) => ({ ...prev, full_name: e.target.value }))}
                placeholder="Enter your full name"
                className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all"
                data-testid="profile-name-input"
              />
            </div>

            <div>
              <label className="block text-sm font-medium mb-2">Email (Optional)</label>
              <input
                type="email"
                value={formData.email}
                onChange={(e) => setFormData((prev) => ({ ...prev, email: e.target.value }))}
                placeholder="Enter your email"
                className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all"
                data-testid="profile-email-input"
              />
            </div>

            <button
              type="submit"
              disabled={loading}
              className="w-full py-4 bg-primary text-white rounded-xl font-semibold hover:bg-primary/90 transition-all disabled:opacity-50 flex items-center justify-center gap-2"
              data-testid="update-profile-btn"
            >
              {loading ? <Loader2 className="w-5 h-5 animate-spin" /> : "Update Profile"}
            </button>
          </form>
        </div>

        <div className="bg-card border border-border/50 rounded-2xl p-6">
          <h3 className="font-semibold mb-4">Account</h3>
          <div className="space-y-2 text-sm">
            <div className="flex justify-between">
              <span className="text-muted-foreground">Phone Number</span>
              <span>{user?.phone}</span>
            </div>
            <div className="flex justify-between">
              <span className="text-muted-foreground">Member Since</span>
              <span>{new Date(user?.created_at).toLocaleDateString()}</span>
            </div>
            <div className="flex justify-between">
              <span className="text-muted-foreground">Verification</span>
              <span className={user?.is_verified ? "text-emerald-500" : "text-yellow-500"}>
                {user?.is_verified ? "Verified" : "Pending"}
              </span>
            </div>
          </div>
        </div>

        <button
          onClick={logout}
          className="w-full py-4 bg-red-500/10 text-red-500 border border-red-500/30 rounded-xl font-semibold hover:bg-red-500/20 transition-all flex items-center justify-center gap-2"
          data-testid="profile-logout-btn"
        >
          <LogOut className="w-5 h-5" />
          Logout
        </button>
      </div>
    </PageTransition>
  );
};

// ===================== MAIN APP =====================
function App() {
  return (
    <AuthProvider>
      <div className="App">
        <Toaster
          position="top-center"
          toastOptions={{
            style: {
              background: "#18181b",
              color: "#fafafa",
              border: "1px solid #27272a",
            },
          }}
        />
        <BrowserRouter>
          <Routes>
            <Route path="/login" element={<LoginPage />} />
            <Route
              path="/"
              element={
                <ProtectedRoute>
                  <Layout>
                    <Dashboard />
                  </Layout>
                </ProtectedRoute>
              }
            />
            <Route
              path="/buy"
              element={
                <ProtectedRoute>
                  <Layout>
                    <BuyTokenPage />
                  </Layout>
                </ProtectedRoute>
              }
            />
            <Route
              path="/history"
              element={
                <ProtectedRoute>
                  <Layout>
                    <HistoryPage />
                  </Layout>
                </ProtectedRoute>
              }
            />
            <Route
              path="/accounts"
              element={
                <ProtectedRoute>
                  <Layout>
                    <SavedAccountsPage />
                  </Layout>
                </ProtectedRoute>
              }
            />
            <Route
              path="/profile"
              element={
                <ProtectedRoute>
                  <Layout>
                    <ProfilePage />
                  </Layout>
                </ProtectedRoute>
              }
            />
            <Route
              path="/payment/callback"
              element={<PaymentCallbackPage />}
            />
            <Route path="*" element={<Navigate to="/" replace />} />
          </Routes>
        </BrowserRouter>
      </div>
    </AuthProvider>
  );
}

export default App;
