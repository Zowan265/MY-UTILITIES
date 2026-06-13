import React, { useState, useEffect } from "react";
import { motion, AnimatePresence } from "framer-motion";
import { toast } from "sonner";
import axios from "axios";
import { API_URL, BACKEND_URL } from '../config';
import {
  Zap, Droplets, Users, Plus, FileText, Loader2, CreditCard, Wallet
} from "lucide-react";

const api = axios.create({ baseURL: API_URL });
api.interceptors.request.use((config) => {
  const token = localStorage.getItem("auth_token");
  if (token) config.headers.Authorization = `Bearer ${token}`;
  return config;
});

export default function OrganizationDashboardPage() {
  const [organizations, setOrganizations] = useState([]);
  const [selectedOrg, setSelectedOrg] = useState(null);
  const [orgDetails, setOrgDetails] = useState(null);
  const [loading, setLoading] = useState(true);
  const [showRegister, setShowRegister] = useState(false);
  const [showAddMeter, setShowAddMeter] = useState(false);
  const [showPaymentMethods, setShowPaymentMethods] = useState(false);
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
      const detail = error.response?.data?.detail;
      toast.error(detail || "Failed to load organizations. Try logging in again.");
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
      await api.post("/organizations", registerForm);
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

  const submitOrganizationPayment = async (paymentMethod) => {
    try {
      const metersData = selectedMetersForPayment.map(m => ({
        meter_number: m.meter_number,
        provider_code: m.provider_code,
        amount: m.paymentAmount || 0
      }));
      const payload = {
        meters: metersData,
        payment_method: paymentMethod,
        ...(paymentMethod === "cheque" ? {
          cheque_number: chequeForm.cheque_number,
          cheque_date: chequeForm.cheque_date,
          bank_name: chequeForm.bank_name,
          notes: chequeForm.notes
        } : {})
      };
      const response = await api.post(`/organizations/${selectedOrg.id}/payments`, payload);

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
      } else {
        toast.success("Cheque payment request submitted successfully");
      }

      setShowPaymentMethods(false);
      setShowChequeRequest(false);
      setSelectedMetersForPayment([]);
      fetchOrgDetails(selectedOrg.id);
    } catch (error) {
      const detail = error.response?.data?.detail;
      const message = typeof detail === "string"
        ? detail
        : detail?.message || "Failed to submit payment";
      toast.error(message);
    }
  };

  const submitChequeRequest = async () => {
    await submitOrganizationPayment("cheque");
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
          <p className="text-muted-foreground">Manage corporate utility payments via mobile money, wallet, or cheque</p>
        </div>
        {organizations.length === 0 && (
          <button onClick={() => setShowRegister(true)} className="flex items-center gap-2 px-4 py-2 bg-emerald-500 text-white rounded-lg hover:bg-emerald-600 transition-all" data-testid="register-org-btn">
            <Plus className="w-4 h-4" /> Register Organization
          </button>
        )}
      </div>

      {organizations.length === 0 ? (
        <div className="bg-card border border-border/50 rounded-xl p-8 text-center">
          <Users className="w-16 h-16 text-muted-foreground mx-auto mb-4" />
          <h2 className="text-xl font-semibold mb-2">No Organization Registered</h2>
          <p className="text-muted-foreground mb-4">Register your organization to enable bulk utility payments via mobile money, wallet, or cheque.</p>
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
                  className={`p-3 rounded-lg border cursor-pointer transition-all ${selectedOrg?.id === org.id ? "border-emerald-500 bg-emerald-500/10" : "border-border/50 hover:bg-muted/50"}`}
                  data-testid={`org-select-${org.id}`}>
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
                        <button onClick={() => setShowPaymentMethods(true)} className="flex items-center gap-1 px-3 py-1 bg-blue-500 text-white rounded-lg text-sm hover:bg-blue-600 transition-all">
                          <CreditCard className="w-4 h-4" /> Pay Selected ({selectedMetersForPayment.length})
                        </button>
                      )}
                      <button onClick={() => setShowAddMeter(true)} className="flex items-center gap-1 px-3 py-1 bg-emerald-500 text-white rounded-lg text-sm hover:bg-emerald-600 transition-all" data-testid="add-meter-btn">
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
                            <p className="text-xs text-muted-foreground">{req.meters?.length} meters - MWK {req.total_amount.toLocaleString()}</p>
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

      {/* Payment method modal */}
      <AnimatePresence>
        {showPaymentMethods && (
          <motion.div initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }} className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4 overflow-y-auto">
            <motion.div initial={{ scale: 0.9 }} animate={{ scale: 1 }} exit={{ scale: 0.9 }} className="bg-card border border-border/50 rounded-xl p-6 max-w-lg w-full my-8">
              <h3 className="text-lg font-semibold mb-2">Choose payment method</h3>
              <p className="text-sm text-muted-foreground mb-4">
                {selectedMetersForPayment.length} meters · Total MWK {totalChequeAmount.toLocaleString()} (+ platform fee at checkout)
              </p>

              <div className="space-y-3 mb-4">
                <label className="block text-sm font-medium mb-2">Amounts per meter</label>
                {selectedMetersForPayment.map((meter) => (
                  <div key={meter.meter_number} className="flex items-center justify-between p-2 bg-muted/30 rounded-lg">
                    <div>
                      <p className="text-sm font-medium">{meter.meter_number}</p>
                      <p className="text-xs text-muted-foreground">{meter.location_name}</p>
                    </div>
                    <div className="flex items-center gap-2">
                      <span className="text-sm">MWK</span>
                      <input type="number" value={meter.paymentAmount || ""} onChange={(e) => updateMeterPaymentAmount(meter.meter_number, e.target.value)}
                        className="w-32 p-1 bg-background border border-border/50 rounded text-right" placeholder="0" />
                    </div>
                  </div>
                ))}
              </div>

              <div className="space-y-2">
                <button
                  disabled={totalChequeAmount === 0 || selectedOrg?.status !== "approved"}
                  onClick={() => submitOrganizationPayment("paychangu")}
                  className="w-full flex items-center gap-3 p-3 rounded-lg border border-border/50 hover:bg-muted/50 disabled:opacity-50"
                >
                  <CreditCard className="w-5 h-5 text-emerald-500" />
                  <div className="text-left">
                    <p className="font-medium">Mobile money / card</p>
                    <p className="text-xs text-muted-foreground">Pay instantly via PayChangu</p>
                  </div>
                </button>
                <button
                  disabled={totalChequeAmount === 0 || selectedOrg?.status !== "approved"}
                  onClick={() => submitOrganizationPayment("wallet")}
                  className="w-full flex items-center gap-3 p-3 rounded-lg border border-border/50 hover:bg-muted/50 disabled:opacity-50"
                >
                  <Wallet className="w-5 h-5 text-emerald-500" />
                  <div className="text-left">
                    <p className="font-medium">Wallet</p>
                    <p className="text-xs text-muted-foreground">Pay from your SmartPay wallet balance</p>
                  </div>
                </button>
                <button
                  onClick={() => { setShowPaymentMethods(false); setShowChequeRequest(true); }}
                  className="w-full flex items-center gap-3 p-3 rounded-lg border border-border/50 hover:bg-muted/50"
                >
                  <FileText className="w-5 h-5 text-emerald-500" />
                  <div className="text-left">
                    <p className="font-medium">Cheque</p>
                    <p className="text-xs text-muted-foreground">Submit for admin approval</p>
                  </div>
                </button>
              </div>

              <button onClick={() => setShowPaymentMethods(false)} className="w-full mt-4 py-2 bg-muted rounded-lg hover:bg-muted/80 transition-all">Cancel</button>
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
}