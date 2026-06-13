import React, { useState, useEffect } from "react";
import { useSearchParams } from "react-router-dom";
import { motion } from "framer-motion";
import { toast } from "sonner";
import axios from "axios";
import { API_URL } from "../config";
import {
  Bell, Users, AlertCircle, MapPin, Home, Plus, X, Loader2,
  Calendar, Droplets, Zap, CheckCircle, ThumbsUp, Building2, CreditCard, Wallet
} from "lucide-react";

const api = axios.create({ baseURL: API_URL });
api.interceptors.request.use((config) => {
  const token = localStorage.getItem("auth_token");
  if (token) config.headers.Authorization = `Bearer ${token}`;
  return config;
});

const TABS = [
  { id: "reminders", label: "Bill Reminders", icon: Bell },
  { id: "family", label: "Family", icon: Users },
  { id: "emergency", label: "Emergency Credit", icon: AlertCircle },
  { id: "community", label: "Community", icon: MapPin },
  { id: "landlord", label: "Landlord & Tenant", icon: Home },
];

const REPORT_TYPES = [
  { value: "outage", label: "Power Outage" },
  { value: "leak", label: "Water Leak" },
  { value: "meter_fault", label: "Meter Fault" },
  { value: "billing_issue", label: "Billing Issue" },
  { value: "other", label: "Other" },
];

export default function MalawiFeaturesPage() {
  const [searchParams, setSearchParams] = useSearchParams();
  const [activeTab, setActiveTab] = useState(searchParams.get("tab") || "reminders");
  const [loading, setLoading] = useState(true);

  // Reminders
  const [reminders, setReminders] = useState([]);
  const [dueDates, setDueDates] = useState([]);
  const [showAddReminder, setShowAddReminder] = useState(false);
  const [reminderForm, setReminderForm] = useState({
    reminder_type: "before_due", provider_code: "ESCOM", account_number: "",
    days_before: 3, threshold: 50, message: "", enabled: true,
  });

  // Family
  const [families, setFamilies] = useState([]);
  const [showAddFamily, setShowAddFamily] = useState(false);
  const [familyForm, setFamilyForm] = useState({ name: "", description: "" });
  const [activeFamily, setActiveFamily] = useState(null);
  const [memberForm, setMemberForm] = useState({ name: "", phone: "", role: "member" });
  const [meterForm, setMeterForm] = useState({ meter_number: "", provider_code: "ESCOM", nickname: "", monthly_budget: "" });
  const [showAddMember, setShowAddMember] = useState(false);
  const [showAddMeter, setShowAddMeter] = useState(false);
  const [familySpending, setFamilySpending] = useState(null);

  // Emergency credit
  const [eligibility, setEligibility] = useState(null);
  const [credits, setCredits] = useState([]);
  const [creditForm, setCreditForm] = useState({ provider_code: "ESCOM", account_number: "", amount: 5000, reason: "" });

  // Community
  const [reports, setReports] = useState([]);
  const [showAddReport, setShowAddReport] = useState(false);
  const [reportForm, setReportForm] = useState({
    report_type: "outage", provider_code: "ESCOM", title: "", description: "", area: "", district: "",
  });

  // Landlord
  const [properties, setProperties] = useState({ owned: [], rented: [], tenant_assignments: [] });
  const [bills, setBills] = useState({ as_landlord: [], as_tenant: [] });
  const [showAddProperty, setShowAddProperty] = useState(false);
  const [propertyForm, setPropertyForm] = useState({ name: "", address: "", district: "" });
  const [activeProperty, setActiveProperty] = useState(null);
  const [unitForm, setUnitForm] = useState({ unit_name: "", meter_number: "", provider_code: "ESCOM", monthly_rent: "" });
  const [tenantForm, setTenantForm] = useState({ tenant_name: "", tenant_phone: "", unit_id: "" });
  const [billForm, setBillForm] = useState({ unit_id: "", amount: "", bill_type: "utilities", due_date: "", description: "" });
  const [showAddUnit, setShowAddUnit] = useState(false);
  const [showInviteTenant, setShowInviteTenant] = useState(false);
  const [showAddBill, setShowAddBill] = useState(false);
  const [payableUnits, setPayableUnits] = useState([]);
  const [selectedUnitsForPayment, setSelectedUnitsForPayment] = useState([]);
  const [showLandlordPayment, setShowLandlordPayment] = useState(false);

  useEffect(() => {
    const tab = searchParams.get("tab");
    if (tab && TABS.some((t) => t.id === tab)) setActiveTab(tab);
  }, [searchParams]);

  useEffect(() => { fetchTabData(activeTab); }, [activeTab]);

  const switchTab = (tabId) => {
    setActiveTab(tabId);
    setSearchParams({ tab: tabId });
  };

  const fetchTabData = async (tab) => {
    setLoading(true);
    try {
      if (tab === "reminders") {
        const [r, d] = await Promise.all([
          api.get("/scheduling/reminders").catch(() => ({ data: [] })),
          api.get("/scheduling/due-dates").catch(() => ({ data: [] })),
        ]);
        setReminders(r.data || []);
        setDueDates(d.data || []);
      } else if (tab === "family") {
        const res = await api.get("/families").catch(() => ({ data: [] }));
        setFamilies(res.data || []);
      } else if (tab === "emergency") {
        const [e, c] = await Promise.all([
          api.get("/emergency-credit/eligibility").catch(() => ({ data: null })),
          api.get("/emergency-credit").catch(() => ({ data: [] })),
        ]);
        setEligibility(e.data);
        setCredits(c.data || []);
      } else if (tab === "community") {
        const res = await api.get("/community/reports").catch(() => ({ data: [] }));
        setReports(res.data || []);
      } else if (tab === "landlord") {
        const [p, b, u] = await Promise.all([
          api.get("/landlord/properties").catch(() => ({ data: { owned: [], rented: [] } })),
          api.get("/landlord/bills").catch(() => ({ data: { as_landlord: [], as_tenant: [] } })),
          api.get("/landlord/units").catch(() => ({ data: { units: [] } })),
        ]);
        setProperties(p.data || { owned: [], rented: [] });
        setBills(b.data || { as_landlord: [], as_tenant: [] });
        setPayableUnits(u.data?.units || []);
      }
    } finally {
      setLoading(false);
    }
  };

  const createReminder = async () => {
    try {
      await api.post("/scheduling/reminders", reminderForm);
      toast.success("Reminder created");
      setShowAddReminder(false);
      fetchTabData("reminders");
    } catch (e) {
      toast.error(e.response?.data?.detail || "Failed to create reminder");
    }
  };

  const createFamily = async () => {
    try {
      await api.post("/families", familyForm);
      toast.success("Family household created");
      setShowAddFamily(false);
      fetchTabData("family");
    } catch (e) {
      toast.error(e.response?.data?.detail || "Failed to create family");
    }
  };

  const addFamilyMember = async () => {
    if (!activeFamily) return;
    try {
      await api.post(`/families/${activeFamily.id}/members`, memberForm);
      toast.success("Member added");
      setShowAddMember(false);
      fetchTabData("family");
    } catch (e) {
      toast.error(e.response?.data?.detail || "Failed to add member");
    }
  };

  const addFamilyMeter = async () => {
    if (!activeFamily) return;
    try {
      const payload = { ...meterForm };
      if (payload.monthly_budget) payload.monthly_budget = parseFloat(payload.monthly_budget);
      else delete payload.monthly_budget;
      await api.post(`/families/${activeFamily.id}/meters`, payload);
      toast.success("Meter added to family");
      setShowAddMeter(false);
      fetchTabData("family");
    } catch (e) {
      toast.error(e.response?.data?.detail || "Failed to add meter");
    }
  };

  const loadFamilySpending = async (family) => {
    setActiveFamily(family);
    try {
      const res = await api.get(`/families/${family.id}/spending`);
      setFamilySpending(res.data);
    } catch {
      toast.error("Failed to load spending");
    }
  };

  const requestCredit = async () => {
    if (!creditForm.account_number) {
      toast.error("Meter / account number is required");
      return;
    }
    try {
      const res = await api.post("/emergency-credit/request", creditForm);
      toast.success(res.data.message || "Emergency credit disbursed via PayChangu");
      if (res.data.credit?.token) {
        toast.info(`Token issued: ${res.data.credit.token.slice(0, 12)}...`, { duration: 8000 });
      }
      fetchTabData("emergency");
    } catch (e) {
      toast.error(e.response?.data?.detail || "Credit request failed");
    }
  };

  const createReport = async () => {
    try {
      await api.post("/community/reports", reportForm);
      toast.success("Report submitted to community");
      setShowAddReport(false);
      fetchTabData("community");
    } catch (e) {
      toast.error(e.response?.data?.detail || "Failed to submit report");
    }
  };

  const upvoteReport = async (reportId) => {
    try {
      await api.post(`/community/reports/${reportId}/upvote`);
      fetchTabData("community");
    } catch {
      toast.error("Failed to upvote");
    }
  };

  const createProperty = async () => {
    try {
      await api.post("/landlord/properties", propertyForm);
      toast.success("Property created");
      setShowAddProperty(false);
      fetchTabData("landlord");
    } catch (e) {
      toast.error(e.response?.data?.detail || "Failed to create property");
    }
  };

  const addUnit = async () => {
    if (!activeProperty) return;
    try {
      const payload = { ...unitForm };
      if (payload.monthly_rent) payload.monthly_rent = parseFloat(payload.monthly_rent);
      else delete payload.monthly_rent;
      await api.post(`/landlord/properties/${activeProperty.id}/units`, payload);
      toast.success("Unit added");
      setShowAddUnit(false);
      fetchTabData("landlord");
    } catch (e) {
      toast.error(e.response?.data?.detail || "Failed to add unit");
    }
  };

  const inviteTenant = async () => {
    try {
      await api.post("/landlord/tenants/invite", tenantForm);
      toast.success("Tenant invited");
      setShowInviteTenant(false);
      fetchTabData("landlord");
    } catch (e) {
      toast.error(e.response?.data?.detail || "Failed to invite tenant");
    }
  };

  const createBill = async () => {
    try {
      await api.post("/landlord/bills", {
        ...billForm,
        amount: parseFloat(billForm.amount),
      });
      toast.success("Bill sent to tenant");
      setShowAddBill(false);
      fetchTabData("landlord");
    } catch (e) {
      toast.error(e.response?.data?.detail || "Failed to create bill");
    }
  };

  const toggleUnitForPayment = (unit) => {
    setSelectedUnitsForPayment((prev) => {
      const exists = prev.find((u) => u.unit_id === unit.unit_id);
      if (exists) return prev.filter((u) => u.unit_id !== unit.unit_id);
      return [...prev, { ...unit, paymentAmount: 0 }];
    });
  };

  const updateUnitPaymentAmount = (unitId, amount) => {
    setSelectedUnitsForPayment((prev) =>
      prev.map((u) => (u.unit_id === unitId ? { ...u, paymentAmount: parseFloat(amount) || 0 } : u))
    );
  };

  const totalLandlordPayment = selectedUnitsForPayment.reduce(
    (sum, u) => sum + (u.paymentAmount || 0),
    0
  );

  const submitLandlordPayment = async (paymentMethod) => {
    try {
      const meters = selectedUnitsForPayment.map((u) => ({
        unit_id: u.unit_id,
        amount: u.paymentAmount || 0,
      }));
      const response = await api.post("/landlord/payments", {
        meters,
        payment_method: paymentMethod,
      });

      if (paymentMethod === "paychangu") {
        const tx = response.data.transaction;
        if (tx?.id) {
          const payRes = await api.post(`/payments/initiate?transaction_id=${tx.id}`);
          const checkoutUrl = payRes.data.payment_url;
          if (checkoutUrl) {
            window.location.href = checkoutUrl;
            return;
          }
        }
        toast.error("Could not start PayChangu checkout");
        return;
      }

      if (paymentMethod === "wallet") {
        toast.success(`Wallet payment complete — ${response.data.tokens?.length || 0} tokens issued`);
      }

      setShowLandlordPayment(false);
      setSelectedUnitsForPayment([]);
      fetchTabData("landlord");
    } catch (error) {
      const detail = error.response?.data?.detail;
      const message = typeof detail === "string"
        ? detail
        : detail?.message || "Payment failed";
      toast.error(message);
    }
  };

  if (loading && activeTab === "reminders" && reminders.length === 0) {
    return (
      <div className="flex items-center justify-center py-20">
        <Loader2 className="w-8 h-8 animate-spin text-emerald-500" />
      </div>
    );
  }

  return (
    <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} className="space-y-6" data-testid="malawi-features">
      <div>
        <h1 className="text-2xl font-bold">Malawi Utility Features</h1>
        <p className="text-muted-foreground">Reminders, family management, emergency credit, community reporting, and landlord tools</p>
      </div>

      <div className="flex gap-2 overflow-x-auto pb-2">
        {TABS.map((tab) => (
          <button
            key={tab.id}
            onClick={() => switchTab(tab.id)}
            className={`flex items-center gap-2 px-4 py-2 rounded-lg whitespace-nowrap transition-all ${
              activeTab === tab.id ? "bg-emerald-500 text-white" : "bg-card border border-border/50 hover:bg-muted"
            }`}
            data-testid={`tab-${tab.id}`}
          >
            <tab.icon className="w-4 h-4" />
            {tab.label}
          </button>
        ))}
      </div>

      {/* Bill Reminders */}
      {activeTab === "reminders" && (
        <div className="space-y-4">
          <div className="flex justify-between items-center">
            <h2 className="font-semibold flex items-center gap-2"><Bell className="w-5 h-5 text-yellow-500" /> Smart Bill Reminders</h2>
            <button onClick={() => setShowAddReminder(true)} className="flex items-center gap-1 px-3 py-1 bg-emerald-500 text-white rounded-lg text-sm">
              <Plus className="w-4 h-4" /> Add Reminder
            </button>
          </div>
          {reminders.length === 0 ? (
            <div className="bg-card border border-border/50 rounded-xl p-8 text-center">
              <Calendar className="w-12 h-12 text-muted-foreground mx-auto mb-3" />
              <p className="font-medium">No reminders yet</p>
              <p className="text-sm text-muted-foreground">Set reminders for due dates or low meter balance</p>
            </div>
          ) : (
            <div className="grid gap-3">
              {reminders.map((r) => (
                <div key={r.id} className="bg-card border border-border/50 rounded-xl p-4 flex justify-between items-center">
                  <div>
                    <p className="font-medium">{r.provider_code} — {r.reminder_type.replace("_", " ")}</p>
                    <p className="text-sm text-muted-foreground">
                      {r.account_number && `Meter: ${r.account_number} · `}
                      {r.days_before ? `${r.days_before} days before` : r.threshold ? `Below ${r.threshold} units` : ""}
                    </p>
                  </div>
                  <span className={`text-xs px-2 py-1 rounded-full ${r.enabled ? "bg-emerald-500/10 text-emerald-600" : "bg-muted text-muted-foreground"}`}>
                    {r.enabled ? "Active" : "Paused"}
                  </span>
                </div>
              ))}
            </div>
          )}
          {dueDates.length > 0 && (
            <div className="bg-card border border-border/50 rounded-xl p-4">
              <h3 className="font-semibold mb-3">Tracked Due Dates</h3>
              {dueDates.map((d) => (
                <div key={d.id} className="flex justify-between py-2 border-b border-border/30 last:border-0">
                  <span>{d.nickname || d.provider_code} — Day {d.due_day}</span>
                  <span className="text-sm text-muted-foreground">{d.account_number}</span>
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {/* Family */}
      {activeTab === "family" && (
        <div className="space-y-4">
          <div className="flex justify-between items-center">
            <h2 className="font-semibold flex items-center gap-2"><Users className="w-5 h-5 text-blue-500" /> Family Utility Management</h2>
            <button onClick={() => setShowAddFamily(true)} className="flex items-center gap-1 px-3 py-1 bg-emerald-500 text-white rounded-lg text-sm">
              <Plus className="w-4 h-4" /> Create Family
            </button>
          </div>
          {families.length === 0 ? (
            <div className="bg-card border border-border/50 rounded-xl p-8 text-center">
              <Users className="w-12 h-12 text-muted-foreground mx-auto mb-3" />
              <p className="font-medium">No family households yet</p>
              <p className="text-sm text-muted-foreground">Create a household to manage shared meters and budgets</p>
            </div>
          ) : (
            <div className="grid md:grid-cols-2 gap-4">
              {families.map((f) => (
                <div key={f.id} className="bg-card border border-border/50 rounded-xl p-4">
                  <h3 className="font-semibold">{f.name}</h3>
                  <p className="text-sm text-muted-foreground mb-3">{f.members?.length || 0} members · {f.meters?.length || 0} meters</p>
                  <div className="flex gap-2 flex-wrap">
                    <button onClick={() => { setActiveFamily(f); setShowAddMember(true); }} className="text-xs px-2 py-1 bg-muted rounded-lg">Add Member</button>
                    <button onClick={() => { setActiveFamily(f); setShowAddMeter(true); }} className="text-xs px-2 py-1 bg-muted rounded-lg">Add Meter</button>
                    <button onClick={() => loadFamilySpending(f)} className="text-xs px-2 py-1 bg-emerald-500/10 text-emerald-600 rounded-lg">View Spending</button>
                  </div>
                  {familySpending?.family_id === f.id && (
                    <div className="mt-3 p-3 bg-muted/50 rounded-lg text-sm">
                      <p className="font-medium">This month: MWK {familySpending.month_total?.toLocaleString()}</p>
                      <p className="text-muted-foreground">{familySpending.transaction_count} transactions</p>
                    </div>
                  )}
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {/* Emergency Credit */}
      {activeTab === "emergency" && (
        <div className="space-y-4">
          <h2 className="font-semibold flex items-center gap-2"><AlertCircle className="w-5 h-5 text-orange-500" /> Emergency Credit (Line of Credit)</h2>
          <div className="bg-card border border-border/50 rounded-xl p-4 text-sm text-muted-foreground space-y-2">
            <p>Credit is paid to your utility provider from our <strong className="text-foreground">PayChangu main balance</strong> immediately.</p>
            <p>You have <strong className="text-foreground">21 days</strong> to repay. If unpaid, your <strong className="text-foreground">next purchase</strong> on this site deducts the outstanding balance first, then pays your new utility amount.</p>
          </div>
          {eligibility?.outstanding?.has_outstanding && (
            <div className="rounded-xl p-4 border bg-orange-500/10 border-orange-500/30">
              <p className="font-medium text-orange-700">Outstanding credit: MWK {eligibility.outstanding.remaining?.toLocaleString()}</p>
              <p className="text-sm text-muted-foreground mt-1">
                Due {eligibility.outstanding.due_date ? new Date(eligibility.outstanding.due_date).toLocaleDateString() : "soon"}
                {eligibility.outstanding.is_overdue ? " — overdue" : ""}. Will be deducted on your next purchase.
              </p>
            </div>
          )}
          {eligibility && (
            <div className={`rounded-xl p-4 border ${eligibility.eligible ? "bg-emerald-500/10 border-emerald-500/30" : "bg-muted border-border/50"}`}>
              <p className="font-medium">{eligibility.eligible ? "You are eligible for emergency credit" : "Not currently eligible for new credit"}</p>
              <p className="text-sm text-muted-foreground mt-1">
                {eligibility.eligible
                  ? `Up to MWK ${eligibility.max_amount?.toLocaleString()} · ${eligibility.credit_term_days || 21}-day repayment term`
                  : eligibility.reason}
              </p>
            </div>
          )}
          {eligibility?.eligible && (
            <div className="bg-card border border-border/50 rounded-xl p-4 space-y-3">
              <div className="grid sm:grid-cols-2 gap-3">
                <select value={creditForm.provider_code} onChange={(e) => setCreditForm({ ...creditForm, provider_code: e.target.value })} className="input-field">
                  <option value="ESCOM">ESCOM</option>
                  <option value="LWB">LWB</option>
                  <option value="BWB">BWB</option>
                </select>
                <input placeholder="Meter / Account number" value={creditForm.account_number} onChange={(e) => setCreditForm({ ...creditForm, account_number: e.target.value })} className="input-field" />
                <input type="number" placeholder="Amount (MWK)" value={creditForm.amount} onChange={(e) => setCreditForm({ ...creditForm, amount: parseFloat(e.target.value) || 0 })} className="input-field" />
                <input placeholder="Reason (optional)" value={creditForm.reason} onChange={(e) => setCreditForm({ ...creditForm, reason: e.target.value })} className="input-field" />
              </div>
              <button onClick={requestCredit} className="px-4 py-2 bg-orange-500 text-white rounded-lg text-sm font-medium">Disburse Credit via PayChangu</button>
            </div>
          )}
          {credits.length > 0 && (
            <div className="space-y-2">
              <h3 className="font-medium text-sm">Credit History</h3>
              {credits.map((c) => (
                <div key={c.id} className="bg-card border border-border/50 rounded-xl p-4">
                  <div className="flex justify-between items-start">
                    <div>
                      <p className="font-medium">MWK {c.amount?.toLocaleString()} — {c.provider_code}</p>
                      <p className="text-sm text-muted-foreground">
                        Repaid: MWK {(c.amount_repaid || 0).toLocaleString()} · Due {c.due_date ? new Date(c.due_date).toLocaleDateString() : "—"}
                      </p>
                      {c.token && <p className="text-xs font-mono text-emerald-600 mt-1">Token: {c.token}</p>}
                    </div>
                    <span className={`text-xs px-2 py-1 rounded-full h-fit ${
                      c.status === "repaid" ? "bg-emerald-500/10 text-emerald-600" : "bg-orange-500/10 text-orange-600"
                    }`}>{c.status}</span>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {/* Community */}
      {activeTab === "community" && (
        <div className="space-y-4">
          <div className="flex justify-between items-center">
            <h2 className="font-semibold flex items-center gap-2"><MapPin className="w-5 h-5 text-red-500" /> Community Reporting</h2>
            <button onClick={() => setShowAddReport(true)} className="flex items-center gap-1 px-3 py-1 bg-emerald-500 text-white rounded-lg text-sm">
              <Plus className="w-4 h-4" /> Report Issue
            </button>
          </div>
          {reports.length === 0 ? (
            <div className="bg-card border border-border/50 rounded-xl p-8 text-center">
              <MapPin className="w-12 h-12 text-muted-foreground mx-auto mb-3" />
              <p className="font-medium">No community reports yet</p>
              <p className="text-sm text-muted-foreground">Be the first to report an outage or fault in your area</p>
            </div>
          ) : (
            <div className="space-y-3">
              {reports.map((r) => (
                <div key={r.id} className="bg-card border border-border/50 rounded-xl p-4">
                  <div className="flex justify-between items-start mb-2">
                    <div>
                      <span className="text-xs px-2 py-0.5 bg-red-500/10 text-red-600 rounded-full mr-2">{r.report_type.replace("_", " ")}</span>
                      <span className="text-xs text-muted-foreground">{r.provider_code}</span>
                    </div>
                    <span className="text-xs text-muted-foreground">{r.area}</span>
                  </div>
                  <h3 className="font-medium">{r.title}</h3>
                  <p className="text-sm text-muted-foreground mt-1">{r.description}</p>
                  <div className="flex items-center gap-3 mt-3">
                    <button onClick={() => upvoteReport(r.id)} className={`flex items-center gap-1 text-sm ${r.user_upvoted ? "text-emerald-600" : "text-muted-foreground"}`}>
                      <ThumbsUp className="w-4 h-4" /> {r.upvote_count || 0}
                    </button>
                    <span className="text-xs text-muted-foreground">Status: {r.status}</span>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {/* Landlord */}
      {activeTab === "landlord" && (
        <div className="space-y-4">
          <div className="flex justify-between items-center flex-wrap gap-2">
            <h2 className="font-semibold flex items-center gap-2"><Building2 className="w-5 h-5 text-purple-500" /> Landlord & Tenant</h2>
            <div className="flex gap-2 flex-wrap">
              {selectedUnitsForPayment.length > 0 && (
                <button
                  onClick={() => setShowLandlordPayment(true)}
                  className="flex items-center gap-1 px-3 py-1 bg-blue-500 text-white rounded-lg text-sm"
                >
                  <CreditCard className="w-4 h-4" /> Pay Selected ({selectedUnitsForPayment.length})
                </button>
              )}
              <button onClick={() => setShowAddProperty(true)} className="flex items-center gap-1 px-3 py-1 bg-emerald-500 text-white rounded-lg text-sm">
                <Plus className="w-4 h-4" /> Add Property
              </button>
            </div>
          </div>

          {payableUnits.length > 0 && (
            <div className="bg-card border border-border/50 rounded-xl p-4">
              <h3 className="font-semibold mb-1">Pay Multiple Units</h3>
              <p className="text-sm text-muted-foreground mb-4">
                Select Airbnb or rental units and pay all utility bills in one checkout — no more one-by-one payments.
              </p>
              <div className="space-y-2 max-h-72 overflow-y-auto">
                {payableUnits.map((unit) => {
                  const isSelected = selectedUnitsForPayment.find((u) => u.unit_id === unit.unit_id);
                  const isElectricity = unit.provider_code === "ESCOM";
                  return (
                    <div
                      key={unit.unit_id}
                      className={`flex items-center justify-between p-3 rounded-lg border transition-all ${
                        isSelected ? "border-blue-500 bg-blue-500/10" : "border-border/50 hover:bg-muted/50"
                      }`}
                    >
                      <div className="flex items-center gap-3 min-w-0">
                        <input
                          type="checkbox"
                          checked={!!isSelected}
                          onChange={() => toggleUnitForPayment(unit)}
                          className="w-4 h-4 rounded shrink-0"
                        />
                        <div className={`p-2 rounded-lg shrink-0 ${isElectricity ? "bg-yellow-500/10" : "bg-blue-500/10"}`}>
                          {isElectricity ? <Zap className="w-4 h-4 text-yellow-500" /> : <Droplets className="w-4 h-4 text-blue-500" />}
                        </div>
                        <div className="min-w-0">
                          <p className="font-medium text-sm truncate">{unit.unit_name} · {unit.meter_number}</p>
                          <p className="text-xs text-muted-foreground truncate">{unit.property_name}{unit.tenant ? ` — ${unit.tenant.name}` : " — vacant"}</p>
                        </div>
                      </div>
                      <span className="text-xs text-muted-foreground shrink-0 ml-2">{unit.provider_code}</span>
                    </div>
                  );
                })}
              </div>
            </div>
          )}

          {properties.owned?.length === 0 && properties.rented?.length === 0 ? (
            <div className="bg-card border border-border/50 rounded-xl p-8 text-center">
              <Home className="w-12 h-12 text-muted-foreground mx-auto mb-3" />
              <p className="font-medium">No properties yet</p>
              <p className="text-sm text-muted-foreground">Landlords can add properties, units, and invite tenants</p>
            </div>
          ) : (
            <>
              {properties.owned?.map((p) => (
                <div key={p.id} className="bg-card border border-border/50 rounded-xl p-4">
                  <h3 className="font-semibold">{p.name}</h3>
                  <p className="text-sm text-muted-foreground">{p.address} · {p.units?.length || 0} units</p>
                  <div className="flex gap-2 mt-3 flex-wrap">
                    <button onClick={() => { setActiveProperty(p); setShowAddUnit(true); }} className="text-xs px-2 py-1 bg-muted rounded-lg">Add Unit</button>
                    <button onClick={() => { setActiveProperty(p); setShowInviteTenant(true); }} className="text-xs px-2 py-1 bg-muted rounded-lg">Invite Tenant</button>
                    <button onClick={() => { setActiveProperty(p); setShowAddBill(true); }} className="text-xs px-2 py-1 bg-emerald-500/10 text-emerald-600 rounded-lg">Send Bill</button>
                  </div>
                  {p.units?.length > 0 && (
                    <div className="mt-3 space-y-1">
                      {p.units.map((u) => (
                        <div key={u.id} className="text-sm flex justify-between py-1 border-t border-border/30">
                          <span>{u.unit_name} {u.tenant ? `— ${u.tenant.name}` : "— vacant"}</span>
                          <span className="text-muted-foreground">{u.meter_number || "No meter"}</span>
                        </div>
                      ))}
                    </div>
                  )}
                </div>
              ))}
              {bills.as_tenant?.length > 0 && (
                <div className="bg-card border border-border/50 rounded-xl p-4">
                  <h3 className="font-semibold mb-3">Your Tenant Bills</h3>
                  {bills.as_tenant.map((b) => (
                    <div key={b.id} className="flex justify-between py-2 border-b border-border/30 last:border-0">
                      <span>{b.property_name} — {b.bill_type}</span>
                      <span className="font-medium">MWK {b.amount?.toLocaleString()}</span>
                    </div>
                  ))}
                </div>
              )}
            </>
          )}
        </div>
      )}

      {/* Modals */}
      {showAddReminder && (
        <Modal title="Add Bill Reminder" onClose={() => setShowAddReminder(false)}>
          <div className="space-y-3">
            <select value={reminderForm.reminder_type} onChange={(e) => setReminderForm({ ...reminderForm, reminder_type: e.target.value })} className="input-field w-full">
              <option value="before_due">Before Due Date</option>
              <option value="low_balance">Low Balance</option>
              <option value="custom">Custom</option>
            </select>
            <select value={reminderForm.provider_code} onChange={(e) => setReminderForm({ ...reminderForm, provider_code: e.target.value })} className="input-field w-full">
              <option value="ESCOM">ESCOM</option>
              <option value="LWB">LWB</option>
              <option value="DSTV">DStv</option>
            </select>
            <input placeholder="Meter / Account number" value={reminderForm.account_number} onChange={(e) => setReminderForm({ ...reminderForm, account_number: e.target.value })} className="input-field w-full" />
            {reminderForm.reminder_type === "before_due" && (
              <input type="number" placeholder="Days before due" value={reminderForm.days_before} onChange={(e) => setReminderForm({ ...reminderForm, days_before: parseInt(e.target.value) || 3 })} className="input-field w-full" />
            )}
            {reminderForm.reminder_type === "low_balance" && (
              <input type="number" placeholder="Balance threshold (units)" value={reminderForm.threshold} onChange={(e) => setReminderForm({ ...reminderForm, threshold: parseFloat(e.target.value) || 50 })} className="input-field w-full" />
            )}
            <button onClick={createReminder} className="w-full py-2 bg-emerald-500 text-white rounded-lg">Save Reminder</button>
          </div>
        </Modal>
      )}

      {showAddFamily && (
        <Modal title="Create Family Household" onClose={() => setShowAddFamily(false)}>
          <div className="space-y-3">
            <input placeholder="Family name" value={familyForm.name} onChange={(e) => setFamilyForm({ ...familyForm, name: e.target.value })} className="input-field w-full" />
            <input placeholder="Description (optional)" value={familyForm.description} onChange={(e) => setFamilyForm({ ...familyForm, description: e.target.value })} className="input-field w-full" />
            <button onClick={createFamily} className="w-full py-2 bg-emerald-500 text-white rounded-lg">Create</button>
          </div>
        </Modal>
      )}

      {showAddMember && activeFamily && (
        <Modal title={`Add Member to ${activeFamily.name}`} onClose={() => setShowAddMember(false)}>
          <div className="space-y-3">
            <input placeholder="Name" value={memberForm.name} onChange={(e) => setMemberForm({ ...memberForm, name: e.target.value })} className="input-field w-full" />
            <input placeholder="Phone" value={memberForm.phone} onChange={(e) => setMemberForm({ ...memberForm, phone: e.target.value })} className="input-field w-full" />
            <select value={memberForm.role} onChange={(e) => setMemberForm({ ...memberForm, role: e.target.value })} className="input-field w-full">
              <option value="admin">Admin</option>
              <option value="member">Member</option>
              <option value="child">Child</option>
            </select>
            <button onClick={addFamilyMember} className="w-full py-2 bg-emerald-500 text-white rounded-lg">Add Member</button>
          </div>
        </Modal>
      )}

      {showAddMeter && activeFamily && (
        <Modal title={`Add Meter to ${activeFamily.name}`} onClose={() => setShowAddMeter(false)}>
          <div className="space-y-3">
            <input placeholder="Meter number" value={meterForm.meter_number} onChange={(e) => setMeterForm({ ...meterForm, meter_number: e.target.value })} className="input-field w-full" />
            <select value={meterForm.provider_code} onChange={(e) => setMeterForm({ ...meterForm, provider_code: e.target.value })} className="input-field w-full">
              <option value="ESCOM">ESCOM</option>
              <option value="LWB">LWB</option>
            </select>
            <input placeholder="Nickname" value={meterForm.nickname} onChange={(e) => setMeterForm({ ...meterForm, nickname: e.target.value })} className="input-field w-full" />
            <button onClick={addFamilyMeter} className="w-full py-2 bg-emerald-500 text-white rounded-lg">Add Meter</button>
          </div>
        </Modal>
      )}

      {showAddReport && (
        <Modal title="Report Community Issue" onClose={() => setShowAddReport(false)}>
          <div className="space-y-3">
            <select value={reportForm.report_type} onChange={(e) => setReportForm({ ...reportForm, report_type: e.target.value })} className="input-field w-full">
              {REPORT_TYPES.map((t) => <option key={t.value} value={t.value}>{t.label}</option>)}
            </select>
            <select value={reportForm.provider_code} onChange={(e) => setReportForm({ ...reportForm, provider_code: e.target.value })} className="input-field w-full">
              <option value="ESCOM">ESCOM</option>
              <option value="LWB">LWB</option>
              <option value="BWB">BWB</option>
            </select>
            <input placeholder="Title" value={reportForm.title} onChange={(e) => setReportForm({ ...reportForm, title: e.target.value })} className="input-field w-full" />
            <textarea placeholder="Description" value={reportForm.description} onChange={(e) => setReportForm({ ...reportForm, description: e.target.value })} className="input-field w-full min-h-[80px]" />
            <input placeholder="Area (e.g. Area 47, Lilongwe)" value={reportForm.area} onChange={(e) => setReportForm({ ...reportForm, area: e.target.value })} className="input-field w-full" />
            <input placeholder="District (optional)" value={reportForm.district} onChange={(e) => setReportForm({ ...reportForm, district: e.target.value })} className="input-field w-full" />
            <button onClick={createReport} className="w-full py-2 bg-emerald-500 text-white rounded-lg">Submit Report</button>
          </div>
        </Modal>
      )}

      {showAddProperty && (
        <Modal title="Add Property" onClose={() => setShowAddProperty(false)}>
          <div className="space-y-3">
            <input placeholder="Property name" value={propertyForm.name} onChange={(e) => setPropertyForm({ ...propertyForm, name: e.target.value })} className="input-field w-full" />
            <input placeholder="Address" value={propertyForm.address} onChange={(e) => setPropertyForm({ ...propertyForm, address: e.target.value })} className="input-field w-full" />
            <input placeholder="District" value={propertyForm.district} onChange={(e) => setPropertyForm({ ...propertyForm, district: e.target.value })} className="input-field w-full" />
            <button onClick={createProperty} className="w-full py-2 bg-emerald-500 text-white rounded-lg">Create Property</button>
          </div>
        </Modal>
      )}

      {showAddUnit && activeProperty && (
        <Modal title={`Add Unit — ${activeProperty.name}`} onClose={() => setShowAddUnit(false)}>
          <div className="space-y-3">
            <input placeholder="Unit name (e.g. Flat 2A)" value={unitForm.unit_name} onChange={(e) => setUnitForm({ ...unitForm, unit_name: e.target.value })} className="input-field w-full" />
            <input placeholder="Meter number" value={unitForm.meter_number} onChange={(e) => setUnitForm({ ...unitForm, meter_number: e.target.value })} className="input-field w-full" />
            <input type="number" placeholder="Monthly rent (optional)" value={unitForm.monthly_rent} onChange={(e) => setUnitForm({ ...unitForm, monthly_rent: e.target.value })} className="input-field w-full" />
            <button onClick={addUnit} className="w-full py-2 bg-emerald-500 text-white rounded-lg">Add Unit</button>
          </div>
        </Modal>
      )}

      {showInviteTenant && activeProperty && (
        <Modal title="Invite Tenant" onClose={() => setShowInviteTenant(false)}>
          <div className="space-y-3">
            <select value={tenantForm.unit_id} onChange={(e) => setTenantForm({ ...tenantForm, unit_id: e.target.value })} className="input-field w-full">
              <option value="">Select unit</option>
              {activeProperty.units?.map((u) => <option key={u.id} value={u.id}>{u.unit_name}</option>)}
            </select>
            <input placeholder="Tenant name" value={tenantForm.tenant_name} onChange={(e) => setTenantForm({ ...tenantForm, tenant_name: e.target.value })} className="input-field w-full" />
            <input placeholder="Tenant phone" value={tenantForm.tenant_phone} onChange={(e) => setTenantForm({ ...tenantForm, tenant_phone: e.target.value })} className="input-field w-full" />
            <button onClick={inviteTenant} className="w-full py-2 bg-emerald-500 text-white rounded-lg">Send Invite</button>
          </div>
        </Modal>
      )}

      {showAddBill && activeProperty && (
        <Modal title="Send Tenant Bill" onClose={() => setShowAddBill(false)}>
          <div className="space-y-3">
            <select value={billForm.unit_id} onChange={(e) => setBillForm({ ...billForm, unit_id: e.target.value })} className="input-field w-full">
              <option value="">Select unit</option>
              {activeProperty.units?.map((u) => <option key={u.id} value={u.id}>{u.unit_name}</option>)}
            </select>
            <input type="number" placeholder="Amount (MWK)" value={billForm.amount} onChange={(e) => setBillForm({ ...billForm, amount: e.target.value })} className="input-field w-full" />
            <select value={billForm.bill_type} onChange={(e) => setBillForm({ ...billForm, bill_type: e.target.value })} className="input-field w-full">
              <option value="utilities">Utilities</option>
              <option value="rent">Rent</option>
              <option value="combined">Combined</option>
            </select>
            <input type="date" value={billForm.due_date} onChange={(e) => setBillForm({ ...billForm, due_date: e.target.value })} className="input-field w-full" />
            <button onClick={createBill} className="w-full py-2 bg-emerald-500 text-white rounded-lg">Send Bill</button>
          </div>
        </Modal>
      )}

      {showLandlordPayment && (
        <Modal title="Pay rental utilities" onClose={() => setShowLandlordPayment(false)}>
          <p className="text-sm text-muted-foreground mb-4">
            {selectedUnitsForPayment.length} units · Total MWK {totalLandlordPayment.toLocaleString()} (+ 4% platform fee at checkout)
          </p>
          <div className="space-y-2 max-h-56 overflow-y-auto mb-4">
            {selectedUnitsForPayment.map((unit) => (
              <div key={unit.unit_id} className="flex items-center justify-between p-2 bg-muted/30 rounded-lg gap-2">
                <div className="min-w-0">
                  <p className="text-sm font-medium truncate">{unit.unit_name}</p>
                  <p className="text-xs text-muted-foreground truncate">{unit.property_name} · {unit.meter_number}</p>
                </div>
                <div className="flex items-center gap-2 shrink-0">
                  <span className="text-sm">MWK</span>
                  <input
                    type="number"
                    value={unit.paymentAmount || ""}
                    onChange={(e) => updateUnitPaymentAmount(unit.unit_id, e.target.value)}
                    className="w-28 p-1 bg-background border border-border/50 rounded text-right"
                    placeholder="0"
                  />
                </div>
              </div>
            ))}
          </div>
          <div className="space-y-2">
            <button
              disabled={totalLandlordPayment === 0}
              onClick={() => submitLandlordPayment("paychangu")}
              className="w-full flex items-center gap-3 p-3 rounded-lg border border-border/50 hover:bg-muted/50 disabled:opacity-50"
            >
              <CreditCard className="w-5 h-5 text-emerald-500" />
              <div className="text-left">
                <p className="font-medium">Mobile money / card</p>
                <p className="text-xs text-muted-foreground">One PayChangu checkout for all units</p>
              </div>
            </button>
            <button
              disabled={totalLandlordPayment === 0}
              onClick={() => submitLandlordPayment("wallet")}
              className="w-full flex items-center gap-3 p-3 rounded-lg border border-border/50 hover:bg-muted/50 disabled:opacity-50"
            >
              <Wallet className="w-5 h-5 text-emerald-500" />
              <div className="text-left">
                <p className="font-medium">Wallet</p>
                <p className="text-xs text-muted-foreground">Pay instantly from your SmartPay wallet</p>
              </div>
            </button>
          </div>
        </Modal>
      )}
    </motion.div>
  );
}

function Modal({ title, onClose, children }) {
  return (
    <div className="fixed inset-0 bg-black/60 z-50 flex items-center justify-center p-4" onClick={onClose}>
      <div className="bg-card border border-border/50 rounded-2xl p-6 w-full max-w-md shadow-xl" onClick={(e) => e.stopPropagation()}>
        <div className="flex justify-between items-center mb-4">
          <h3 className="font-semibold">{title}</h3>
          <button onClick={onClose} className="p-1 hover:bg-muted rounded-lg"><X className="w-5 h-5" /></button>
        </div>
        {children}
      </div>
    </div>
  );
}
