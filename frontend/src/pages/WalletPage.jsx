import React, { useState, useEffect } from "react";
import { motion } from "framer-motion";
import { toast } from "sonner";
import axios from "axios";
import { 
  Wallet, Plus, Send, ArrowDownLeft, ArrowUpRight, Clock, RefreshCw,
  CreditCard, Gift, ChevronRight, Settings, History
} from "lucide-react";

const API_URL = process.env.REACT_APP_BACKEND_URL;

export default function WalletPage() {
  const [wallet, setWallet] = useState(null);
  const [transactions, setTransactions] = useState([]);
  const [loading, setLoading] = useState(true);
  const [showAddFunds, setShowAddFunds] = useState(false);
  const [showTransfer, setShowTransfer] = useState(false);
  const [amount, setAmount] = useState("");
  const [recipientPhone, setRecipientPhone] = useState("");
  const [transferNote, setTransferNote] = useState("");
  const [processing, setProcessing] = useState(false);

  const token = localStorage.getItem("token");
  const headers = { Authorization: `Bearer ${token}` };

  useEffect(() => {
    fetchWalletData();
  }, []);

  const fetchWalletData = async () => {
    try {
      const [walletRes, txRes] = await Promise.all([
        axios.get(`${API_URL}/api/wallet`, { headers }),
        axios.get(`${API_URL}/api/wallet/transactions?limit=20`, { headers })
      ]);
      setWallet(walletRes.data);
      setTransactions(txRes.data);
    } catch (error) {
      toast.error("Failed to load wallet");
    } finally {
      setLoading(false);
    }
  };

  const handleAddFunds = async (e) => {
    e.preventDefault();
    if (!amount || parseFloat(amount) < 100) {
      toast.error("Minimum amount is MWK 100");
      return;
    }
    setProcessing(true);
    try {
      const res = await axios.post(`${API_URL}/api/wallet/add-funds`, {
        amount: parseFloat(amount),
        payment_method: "paychangu"
      }, { headers });
      toast.success(res.data.message);
      setShowAddFunds(false);
      setAmount("");
      // In production, redirect to payment gateway
      toast.info("Payment gateway integration pending");
    } catch (error) {
      toast.error(error.response?.data?.detail || "Failed to initiate top-up");
    } finally {
      setProcessing(false);
    }
  };

  const handleTransfer = async (e) => {
    e.preventDefault();
    if (!amount || parseFloat(amount) < 100) {
      toast.error("Minimum transfer is MWK 100");
      return;
    }
    if (!recipientPhone) {
      toast.error("Enter recipient phone number");
      return;
    }
    setProcessing(true);
    try {
      const res = await axios.post(`${API_URL}/api/wallet/transfer`, {
        amount: parseFloat(amount),
        recipient_phone: recipientPhone,
        note: transferNote
      }, { headers });
      toast.success(`Transferred MWK ${parseFloat(amount).toLocaleString()} to ${res.data.recipient}`);
      setShowTransfer(false);
      setAmount("");
      setRecipientPhone("");
      setTransferNote("");
      fetchWalletData();
    } catch (error) {
      toast.error(error.response?.data?.detail || "Transfer failed");
    } finally {
      setProcessing(false);
    }
  };

  if (loading) {
    return (
      <div className="flex items-center justify-center min-h-[60vh]">
        <RefreshCw className="w-8 h-8 animate-spin text-blue-500" />
      </div>
    );
  }

  return (
    <div className="max-w-2xl mx-auto p-4 space-y-6" data-testid="wallet-page">
      {/* Wallet Balance Card */}
      <motion.div
        initial={{ opacity: 0, y: 20 }}
        animate={{ opacity: 1, y: 0 }}
        className="bg-gradient-to-br from-blue-600 to-indigo-700 rounded-2xl p-6 text-white shadow-xl"
      >
        <div className="flex items-center gap-3 mb-4">
          <div className="p-3 bg-white/20 rounded-full">
            <Wallet className="w-6 h-6" />
          </div>
          <div>
            <p className="text-sm text-blue-100">Wallet Balance</p>
            <h2 className="text-3xl font-bold" data-testid="wallet-balance">
              MWK {wallet?.balance?.toLocaleString() || "0"}
            </h2>
          </div>
        </div>
        
        <div className="flex items-center gap-4 text-sm">
          <div className="flex items-center gap-1">
            <Gift className="w-4 h-4" />
            <span data-testid="wallet-points">{wallet?.points || 0} Points</span>
          </div>
          <div className="text-blue-200">
            Worth MWK {((wallet?.points || 0) * 0.5).toLocaleString()}
          </div>
        </div>

        <div className="grid grid-cols-2 gap-3 mt-6">
          <button
            onClick={() => setShowAddFunds(true)}
            className="flex items-center justify-center gap-2 bg-white/20 hover:bg-white/30 rounded-xl py-3 transition-colors"
            data-testid="add-funds-btn"
          >
            <Plus className="w-5 h-5" />
            Add Funds
          </button>
          <button
            onClick={() => setShowTransfer(true)}
            className="flex items-center justify-center gap-2 bg-white/20 hover:bg-white/30 rounded-xl py-3 transition-colors"
            data-testid="transfer-btn"
          >
            <Send className="w-5 h-5" />
            Transfer
          </button>
        </div>
      </motion.div>

      {/* Quick Stats */}
      <div className="grid grid-cols-2 gap-4">
        <div className="bg-white dark:bg-gray-800 rounded-xl p-4 shadow-sm border border-gray-200 dark:border-gray-700">
          <p className="text-sm text-gray-500 dark:text-gray-400">Platform Fee</p>
          <p className="text-xl font-bold text-gray-900 dark:text-white">{wallet?.fee_percent || 4}%</p>
          <p className="text-xs text-gray-400">Per transaction</p>
        </div>
        <div className="bg-white dark:bg-gray-800 rounded-xl p-4 shadow-sm border border-gray-200 dark:border-gray-700">
          <p className="text-sm text-gray-500 dark:text-gray-400">Rewards Rate</p>
          <p className="text-xl font-bold text-green-600">{wallet?.rewards_percent || 2}%</p>
          <p className="text-xs text-gray-400">Points per transaction</p>
        </div>
      </div>

      {/* Recent Transactions */}
      <div className="bg-white dark:bg-gray-800 rounded-xl shadow-sm border border-gray-200 dark:border-gray-700">
        <div className="flex items-center justify-between p-4 border-b border-gray-200 dark:border-gray-700">
          <h3 className="font-semibold text-gray-900 dark:text-white flex items-center gap-2">
            <History className="w-5 h-5" />
            Recent Activity
          </h3>
        </div>
        
        <div className="divide-y divide-gray-200 dark:divide-gray-700">
          {transactions.length === 0 ? (
            <div className="p-8 text-center text-gray-500">
              <Wallet className="w-12 h-12 mx-auto mb-3 opacity-50" />
              <p>No transactions yet</p>
              <p className="text-sm">Add funds to get started</p>
            </div>
          ) : (
            transactions.map((tx) => (
              <div key={tx.id} className="flex items-center justify-between p-4">
                <div className="flex items-center gap-3">
                  <div className={`p-2 rounded-full ${tx.type === 'credit' ? 'bg-green-100 dark:bg-green-900' : 'bg-red-100 dark:bg-red-900'}`}>
                    {tx.type === 'credit' ? (
                      <ArrowDownLeft className={`w-4 h-4 ${tx.type === 'credit' ? 'text-green-600' : 'text-red-600'}`} />
                    ) : (
                      <ArrowUpRight className="w-4 h-4 text-red-600" />
                    )}
                  </div>
                  <div>
                    <p className="font-medium text-gray-900 dark:text-white text-sm">{tx.description}</p>
                    <p className="text-xs text-gray-500">{new Date(tx.created_at).toLocaleDateString()}</p>
                  </div>
                </div>
                <div className="text-right">
                  <p className={`font-semibold ${tx.type === 'credit' ? 'text-green-600' : 'text-red-600'}`}>
                    {tx.type === 'credit' ? '+' : '-'}MWK {tx.amount?.toLocaleString()}
                  </p>
                  {tx.points_earned > 0 && (
                    <p className="text-xs text-green-500">+{tx.points_earned} pts</p>
                  )}
                </div>
              </div>
            ))
          )}
        </div>
      </div>

      {/* Add Funds Modal */}
      {showAddFunds && (
        <div className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
          <motion.div
            initial={{ opacity: 0, scale: 0.9 }}
            animate={{ opacity: 1, scale: 1 }}
            className="bg-white dark:bg-gray-800 rounded-2xl p-6 w-full max-w-md"
          >
            <h3 className="text-xl font-bold text-gray-900 dark:text-white mb-4">Add Funds</h3>
            <form onSubmit={handleAddFunds} className="space-y-4">
              <div>
                <label className="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-1">Amount (MWK)</label>
                <input
                  type="number"
                  value={amount}
                  onChange={(e) => setAmount(e.target.value)}
                  placeholder="Enter amount"
                  min="100"
                  className="w-full px-4 py-3 rounded-xl border border-gray-300 dark:border-gray-600 bg-white dark:bg-gray-700 text-gray-900 dark:text-white focus:ring-2 focus:ring-blue-500"
                  data-testid="add-funds-amount"
                />
              </div>
              
              {amount && parseFloat(amount) >= 100 && (
                <div className="bg-blue-50 dark:bg-blue-900/30 rounded-xl p-4 text-sm">
                  <div className="flex justify-between">
                    <span className="text-gray-600 dark:text-gray-400">Amount</span>
                    <span className="text-gray-900 dark:text-white">MWK {parseFloat(amount).toLocaleString()}</span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-gray-600 dark:text-gray-400">Fee (4%)</span>
                    <span className="text-gray-900 dark:text-white">MWK {(parseFloat(amount) * 0.04).toLocaleString()}</span>
                  </div>
                  <div className="flex justify-between font-bold mt-2 pt-2 border-t border-blue-200 dark:border-blue-700">
                    <span className="text-gray-900 dark:text-white">Total</span>
                    <span className="text-blue-600">MWK {(parseFloat(amount) * 1.04).toLocaleString()}</span>
                  </div>
                  <div className="flex justify-between text-green-600 mt-1">
                    <span>Points you'll earn</span>
                    <span>+{Math.floor(parseFloat(amount) * 0.02)} pts</span>
                  </div>
                </div>
              )}

              <div className="flex gap-3">
                <button
                  type="button"
                  onClick={() => setShowAddFunds(false)}
                  className="flex-1 py-3 rounded-xl border border-gray-300 dark:border-gray-600 text-gray-700 dark:text-gray-300 hover:bg-gray-100 dark:hover:bg-gray-700"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={processing}
                  className="flex-1 py-3 rounded-xl bg-blue-600 text-white hover:bg-blue-700 disabled:opacity-50"
                  data-testid="confirm-add-funds"
                >
                  {processing ? "Processing..." : "Add Funds"}
                </button>
              </div>
            </form>
          </motion.div>
        </div>
      )}

      {/* Transfer Modal */}
      {showTransfer && (
        <div className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
          <motion.div
            initial={{ opacity: 0, scale: 0.9 }}
            animate={{ opacity: 1, scale: 1 }}
            className="bg-white dark:bg-gray-800 rounded-2xl p-6 w-full max-w-md"
          >
            <h3 className="text-xl font-bold text-gray-900 dark:text-white mb-4">Transfer Funds</h3>
            <form onSubmit={handleTransfer} className="space-y-4">
              <div>
                <label className="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-1">Recipient Phone</label>
                <input
                  type="tel"
                  value={recipientPhone}
                  onChange={(e) => setRecipientPhone(e.target.value)}
                  placeholder="0999123456"
                  className="w-full px-4 py-3 rounded-xl border border-gray-300 dark:border-gray-600 bg-white dark:bg-gray-700 text-gray-900 dark:text-white focus:ring-2 focus:ring-blue-500"
                  data-testid="transfer-phone"
                />
              </div>
              <div>
                <label className="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-1">Amount (MWK)</label>
                <input
                  type="number"
                  value={amount}
                  onChange={(e) => setAmount(e.target.value)}
                  placeholder="Enter amount"
                  min="100"
                  className="w-full px-4 py-3 rounded-xl border border-gray-300 dark:border-gray-600 bg-white dark:bg-gray-700 text-gray-900 dark:text-white focus:ring-2 focus:ring-blue-500"
                  data-testid="transfer-amount"
                />
              </div>
              <div>
                <label className="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-1">Note (optional)</label>
                <input
                  type="text"
                  value={transferNote}
                  onChange={(e) => setTransferNote(e.target.value)}
                  placeholder="What's this for?"
                  className="w-full px-4 py-3 rounded-xl border border-gray-300 dark:border-gray-600 bg-white dark:bg-gray-700 text-gray-900 dark:text-white focus:ring-2 focus:ring-blue-500"
                />
              </div>

              {amount && parseFloat(amount) >= 100 && (
                <div className="bg-orange-50 dark:bg-orange-900/30 rounded-xl p-4 text-sm">
                  <div className="flex justify-between">
                    <span className="text-gray-600 dark:text-gray-400">Send</span>
                    <span className="text-gray-900 dark:text-white">MWK {parseFloat(amount).toLocaleString()}</span>
                  </div>
                  <div className="flex justify-between">
                    <span className="text-gray-600 dark:text-gray-400">Fee (4%)</span>
                    <span className="text-gray-900 dark:text-white">MWK {(parseFloat(amount) * 0.04).toLocaleString()}</span>
                  </div>
                  <div className="flex justify-between font-bold mt-2 pt-2 border-t border-orange-200 dark:border-orange-700">
                    <span className="text-gray-900 dark:text-white">Total Deducted</span>
                    <span className="text-orange-600">MWK {(parseFloat(amount) * 1.04).toLocaleString()}</span>
                  </div>
                </div>
              )}

              <div className="flex gap-3">
                <button
                  type="button"
                  onClick={() => { setShowTransfer(false); setAmount(""); setRecipientPhone(""); }}
                  className="flex-1 py-3 rounded-xl border border-gray-300 dark:border-gray-600 text-gray-700 dark:text-gray-300 hover:bg-gray-100 dark:hover:bg-gray-700"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={processing}
                  className="flex-1 py-3 rounded-xl bg-orange-600 text-white hover:bg-orange-700 disabled:opacity-50"
                  data-testid="confirm-transfer"
                >
                  {processing ? "Sending..." : "Send"}
                </button>
              </div>
            </form>
          </motion.div>
        </div>
      )}
    </div>
  );
}
