/**
 * History Page Component
 */
import React, { useState, useEffect } from 'react';
import { motion } from 'framer-motion';
import { History } from 'lucide-react';
import axios from 'axios';
import { toast } from 'sonner';
import TransactionItem from '../components/TransactionItem';

const BACKEND_URL = process.env.REACT_APP_BACKEND_URL;

const HistoryPage = () => {
  const [transactions, setTransactions] = useState([]);
  const [loading, setLoading] = useState(true);

  useEffect(() => { fetchTransactions(); }, []);

  const fetchTransactions = async () => {
    try {
      const token = localStorage.getItem("auth_token");
      const response = await axios.get(`${BACKEND_URL}/api/transactions`, {
        headers: { Authorization: `Bearer ${token}` }
      });
      setTransactions(response.data);
    } catch (error) {
      toast.error("Failed to load transactions");
    } finally {
      setLoading(false);
    }
  };

  if (loading) {
    return (
      <div className="space-y-4">
        <div className="h-8 w-48 loading-shimmer rounded" />
        {[1, 2, 3].map((i) => <div key={i} className="h-20 loading-shimmer rounded-xl" />)}
      </div>
    );
  }

  return (
    <motion.div initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} className="space-y-6">
      <h1 className="text-2xl font-bold">Transaction History</h1>
      {transactions.length > 0 ? (
        <div className="space-y-3">
          {transactions.map((tx) => <TransactionItem key={tx.id} transaction={tx} />)}
        </div>
      ) : (
        <div className="text-center py-12">
          <History className="w-16 h-16 mx-auto mb-4 text-muted-foreground/50" />
          <p className="text-muted-foreground">No transactions yet</p>
        </div>
      )}
    </motion.div>
  );
};

export default HistoryPage;
