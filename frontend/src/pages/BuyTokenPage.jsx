import React, { useState, useEffect } from "react";
import { useNavigate } from "react-router-dom";
import { motion } from "framer-motion";
import { toast } from "sonner";
import axios from "axios";
import { API_URL, BACKEND_URL } from '../config';
import {
  Zap, Droplets, Tv, Receipt, CreditCard, Check, ArrowLeft, MapPin, Loader2, Copy
} from "lucide-react";

const api = axios.create({ baseURL: API_URL });
api.interceptors.request.use((config) => {
  const token = localStorage.getItem("auth_token");
  if (token) config.headers.Authorization = `Bearer ${token}`;
  return config;
});

const PAYMENT_TIMEOUT_SECONDS = 120;

function validatedCustomerName(validation) {
  if (!validation) return null;
  const candidates = [
    validation.customer_name,
    validation.data?.customer_name,
    validation.data?.account_name,
    validation.data?.account_holder,
    validation.data?.account_holder_name,
    validation.data?.holder_name,
    validation.data?.name,
    validation.data?.full_name,
    validation.data?.subscriber_name,
    validation.data?.meter_owner,
    validation.data?.details,
  ];
  for (const value of candidates) {
    if (value != null && String(value).trim()) return String(value).trim();
  }
  return null;
}

function holderLabel(provider) {
  if (provider?.type === "electricity") return "Meter holder";
  if (provider?.type === "water") return "Account holder";
  if (provider?.type === "tax") return "Taxpayer";
  return "Account holder";
}

const CountdownTimer = ({ seconds, onExpire, label }) => {
  const [timeLeft, setTimeLeft] = useState(seconds);
  useEffect(() => {
    if (timeLeft <= 0) { onExpire?.(); return; }
    const timer = setInterval(() => setTimeLeft(prev => prev - 1), 1000);
    return () => clearInterval(timer);
  }, [timeLeft, onExpire]);
  const minutes = Math.floor(timeLeft / 60);
  const secs = timeLeft % 60;
  const isLow = timeLeft < 30;
  return (
    <div className={`text-center ${isLow ? "text-red-500" : "text-amber-500"}`}>
      <p className="text-sm">{label}</p>
      <p className={`text-2xl font-bold font-mono ${isLow ? "animate-pulse" : ""}`}>
        {String(minutes).padStart(2, "0")}:{String(secs).padStart(2, "0")}
      </p>
    </div>
  );
};

export default function BuyTokenPage() {
  const [providers, setProviders] = useState([]);
  const [selectedProvider, setSelectedProvider] = useState(null);
  const [savedAccounts, setSavedAccounts] = useState([]);
  const [step, setStep] = useState(1);
  const [loading, setLoading] = useState(true);
  const [processing, setProcessing] = useState(false);
  const [validating, setValidating] = useState(false);
  const [validationResult, setValidationResult] = useState(null);
  const [checkoutPreview, setCheckoutPreview] = useState(null);
  const [formData, setFormData] = useState({
    account_number: "",
    amount: "",
    location: null,
    useGPS: false,
    package: null,
    customer_name: null,
  });
  const [transaction, setTransaction] = useState(null);
  const navigate = useNavigate();

  const billerMapping = { "ESCOM": "escom", "LWB": "llwb", "BWB": "blwb", "NRWB": "nrwb", "MRA": "mra", "MASM": "masm" };
  const isTaxProvider = selectedProvider?.type === "tax" || selectedProvider?.code === "MRA";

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
    if (!billerId) return { success: true, skipped: true };
    try {
      const response = await api.post(
        "/paychangu/validate",
        {
          biller_id: billerId,
          account_number: formData.account_number,
          amount: parseFloat(formData.amount) || undefined,
        },
        { timeout: 120000 }
      );
      return response.data;
    } catch (error) {
      return { success: false, message: error.response?.data?.detail || "Validation failed" };
    }
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    if (!formData.account_number || !formData.amount) { toast.error("Please fill all required fields"); return; }
    if (selectedProvider?.type === "tv" && !formData.package) { toast.error("Please select a package"); return; }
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
        const holderName = validatedCustomerName(validation);
        if (holderName) {
          setFormData((prev) => ({ ...prev, customer_name: holderName }));
        }
        if (validation.validation_degraded) {
          toast.warning(validation.message || "PayChangu validation timed out — you can still continue.");
        } else if (validation.valid && holderName) {
          toast.success(`Account verified: ${holderName}`);
        } else if (validation.valid) {
          toast.success("Account verified with PayChangu");
        }
      }
    }
    setStep(3);
    const amount = parseFloat(formData.amount);
    if (amount > 0) {
      try {
        const preview = await api.get(`/emergency-credit/checkout-preview?amount=${amount}`);
        setCheckoutPreview(preview.data);
      } catch {
        setCheckoutPreview(null);
      }
    }
  };

  const handleConfirmPayment = async () => {
    setProcessing(true);
    try {
      const holderName =
        formData.customer_name || validatedCustomerName(validationResult);
      const txRes = await api.post("/transactions", {
        provider_code: selectedProvider.code,
        account_number: formData.account_number,
        amount: parseFloat(formData.amount),
        location: formData.location,
        package_name: formData.package?.name || null,
        ...(holderName ? { customer_name: holderName } : {}),
      });
      const payRes = await api.post(`/payments/initiate?transaction_id=${txRes.data.id}`);
      if (payRes.data.payment_url) {
        if (txRes.data.reference) {
          sessionStorage.setItem("pending_payment_ref", txRes.data.reference);
        }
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
    if (provider.type === "tax") return <Receipt className="w-6 h-6 text-purple-500" />;
    return <CreditCard className="w-6 h-6 text-gray-500" />;
  };

  const getProviderColor = (provider) => {
    if (provider.type === "electricity") return "bg-yellow-500/20";
    if (provider.type === "water") return "bg-cyan-500/20";
    if (provider.type === "tv") return "bg-blue-500/20";
    if (provider.type === "tax") return "bg-purple-500/20";
    return "bg-gray-500/20";
  };

  if (loading) return <div className="space-y-6"><div className="h-8 w-48 loading-shimmer rounded" /></div>;

  return (
    <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="max-w-2xl mx-auto" data-testid="buy-token-page">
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
          {["electricity", "water", "tv", "tax"].map(type => {
            const typeProviders = providers.filter(p => p.type === type);
            if (typeProviders.length === 0) return null;
            return (
              <div key={type}>
                <h3 className="text-sm font-medium text-muted-foreground mb-3 flex items-center gap-2">
                  {type === "electricity" && <><Zap className="w-4 h-4 text-yellow-500" /> Electricity</>}
                  {type === "water" && <><Droplets className="w-4 h-4 text-cyan-500" /> Water</>}
                  {type === "tv" && <><Tv className="w-4 h-4 text-blue-500" /> TV Subscriptions</>}
                  {type === "tax" && <><Receipt className="w-4 h-4 text-purple-500" /> Tax</>}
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
          <button onClick={() => { setStep(1); setSelectedProvider(null); setFormData({ account_number: "", amount: "", location: null, useGPS: false, package: null, customer_name: null }); setValidationResult(null); }} className="flex items-center gap-2 text-muted-foreground hover:text-foreground">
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
              <input
                type="text"
                value={formData.account_number}
                onChange={(e) => {
                  setFormData((prev) => ({ ...prev, account_number: e.target.value, customer_name: null }));
                  setValidationResult(null);
                }}
                placeholder={`Enter ${(selectedProvider.account_label || "meter number").toLowerCase()}`}
                className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all" data-testid="meter-input" />
            </div>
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
            {selectedProvider.type !== "tv" && (
              <div>
                <label className="block text-sm font-medium mb-2">Amount (MWK)</label>
                <input type="number" value={formData.amount} onChange={(e) => setFormData((prev) => ({ ...prev, amount: e.target.value }))}
                  placeholder="Enter amount" min={isTaxProvider ? undefined : "100"} step="100"
                  className="w-full px-4 py-3 bg-input/50 border border-border rounded-xl focus:border-primary focus:ring-1 focus:ring-primary transition-all" data-testid="amount-input" />
                {!isTaxProvider && (
                  <div className="flex flex-wrap gap-2 mt-2">
                    {[1000, 2000, 5000, 10000].map((amt) => (
                      <button key={amt} type="button" onClick={() => setFormData((prev) => ({ ...prev, amount: amt.toString() }))} className="px-3 py-1 text-sm bg-muted rounded-lg hover:bg-muted/80 transition-all">
                        MWK {amt.toLocaleString()}
                      </button>
                    ))}
                  </div>
                )}
              </div>
            )}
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
          <button
            onClick={() => {
              setStep(2);
              setValidationResult(null);
              setFormData((prev) => ({ ...prev, customer_name: null }));
            }}
            className="flex items-center gap-2 text-muted-foreground hover:text-foreground"
          >
            <ArrowLeft className="w-4 h-4" /> Back
          </button>
          <h2 className="text-xl font-semibold">Confirm Purchase</h2>
          <div className="p-4 bg-amber-500/10 border border-amber-500/30 rounded-xl">
            <CountdownTimer seconds={PAYMENT_TIMEOUT_SECONDS} onExpire={() => { toast.error("Payment session expired. Please try again."); setStep(2); setValidationResult(null); }} label="Complete payment within" />
          </div>
          {(validationResult?.valid || formData.customer_name) && (
            <div className="bg-emerald-500/10 border border-emerald-500/30 rounded-xl p-4 flex items-center gap-3">
              <div className="w-10 h-10 bg-emerald-500/20 rounded-full flex items-center justify-center"><Check className="w-5 h-5 text-emerald-500" /></div>
              <div>
                <p className="font-medium text-emerald-400">Account verified (PayChangu)</p>
                {(formData.customer_name || validatedCustomerName(validationResult)) && (
                  <p className="text-lg font-semibold text-foreground mt-1">
                    {formData.customer_name || validatedCustomerName(validationResult)}
                  </p>
                )}
                {validationResult?.validation_degraded && (
                  <p className="text-xs text-amber-700 mt-1">Validation was degraded — name may be confirmed at payment.</p>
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
            {selectedProvider.type !== "tv" && (
              <div className="flex justify-between items-center pb-4 border-b border-border/50">
                <span className="text-muted-foreground">{holderLabel(selectedProvider)}</span>
                <span className="font-medium text-right max-w-[60%]">
                  {formData.customer_name || validatedCustomerName(validationResult) || "—"}
                </span>
              </div>
            )}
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
            <div className="flex justify-between items-center pb-4 border-b border-border/50">
              <span className="text-muted-foreground">Utility Amount</span>
              <span className="text-lg font-bold">MWK {parseFloat(formData.amount).toLocaleString()}</span>
            </div>
            {checkoutPreview?.credit_repayment > 0 && (
              <div className="flex justify-between items-center pb-4 border-b border-border/50">
                <span className="text-muted-foreground text-orange-600">
                  Emergency Credit Repayment
                  {checkoutPreview.credit_is_overdue ? " (overdue)" : ""}
                </span>
                <span className="font-medium text-orange-600">
                  MWK {checkoutPreview.credit_repayment.toLocaleString()}
                </span>
              </div>
            )}
            <div className="flex justify-between items-center pb-4 border-b border-border/50">
              <span className="text-muted-foreground">Platform Fee (4%)</span>
              <span className="text-orange-400">
                MWK {(checkoutPreview?.fee ?? parseFloat(formData.amount) * 0.04).toLocaleString()}
              </span>
            </div>
            <div className="flex justify-between items-center">
              <span className="text-muted-foreground">Total</span>
              <span className="text-2xl font-bold text-primary">
                MWK {(checkoutPreview?.total ?? parseFloat(formData.amount) * 1.04).toLocaleString()}
              </span>
            </div>
            {checkoutPreview?.credit_repayment > 0 && (
              <p className="text-xs text-muted-foreground pt-2 border-t border-border/30">
                Outstanding credit is deducted first from your payment, then MWK {parseFloat(formData.amount).toLocaleString()} is sent to {selectedProvider.code}.
              </p>
            )}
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
            {transaction.customer_name && (
              <p className="text-muted-foreground">Account: {transaction.customer_name}</p>
            )}
            <p className="text-muted-foreground">{selectedProvider?.type === "tv" ? "Your subscription has been renewed" : "Your token has been generated"}</p>
          </div>
          <div className="bg-gradient-to-br from-emerald-500/20 to-blue-500/20 border border-emerald-500/30 rounded-2xl p-6 space-y-4">
            <div className="text-center">
              <p className="text-sm text-muted-foreground mb-2">{selectedProvider?.type === "tv" ? "Confirmation Code" : "Your Token"}</p>
              <p className="font-mono text-xl font-bold text-emerald-400 break-all" data-testid="token-value">{transaction.token}</p>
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
}