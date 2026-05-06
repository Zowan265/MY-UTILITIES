/**
 * Payment Callback Page Component
 */
import React, { useState, useEffect } from 'react';
import { useNavigate } from 'react-router-dom';
import { motion } from 'framer-motion';
import { Loader2, Check, X, RefreshCw, Copy } from 'lucide-react';
import axios from 'axios';
import { toast } from 'sonner';
import { useAuth } from '../contexts/AuthContext';

const BACKEND_URL = process.env.REACT_APP_BACKEND_URL;
const API = `${BACKEND_URL}/api`;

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
          <>
            <Loader2 className="w-16 h-16 animate-spin text-primary mx-auto" />
            <h2 className="text-xl font-semibold">Verifying Payment...</h2>
          </>
        )}
        
        {status === "success" && (
          <>
            <div className="w-20 h-20 bg-emerald-500/20 rounded-full flex items-center justify-center mx-auto">
              <Check className="w-10 h-10 text-emerald-500" />
            </div>
            <h2 className="text-2xl font-bold">Payment Successful!</h2>
            {transaction?.token && (
              <div className="token-card rounded-2xl p-6 space-y-4">
                <p className="text-sm text-muted-foreground">Your Token</p>
                <p className="token-value">{transaction.token}</p>
                <button onClick={() => { navigator.clipboard.writeText(transaction.token); toast.success("Token copied!"); }} className="w-full py-3 bg-muted rounded-xl font-medium flex items-center justify-center gap-2">
                  <Copy className="w-4 h-4" /> Copy Token
                </button>
              </div>
            )}
            <button onClick={() => navigate(user ? "/" : "/login")} className="px-6 py-3 bg-primary text-white rounded-xl font-medium">
              {user ? "Go to Dashboard" : "Login"}
            </button>
          </>
        )}
        
        {status === "failed" && (
          <>
            <div className="w-20 h-20 bg-red-500/20 rounded-full flex items-center justify-center mx-auto">
              <X className="w-10 h-10 text-red-500" />
            </div>
            <h2 className="text-2xl font-bold">Payment Failed</h2>
            <button onClick={() => navigate(user ? "/buy" : "/login")} className="px-6 py-3 bg-primary text-white rounded-xl font-medium">
              Try Again
            </button>
          </>
        )}
        
        {status === "pending" && (
          <>
            <div className="w-20 h-20 bg-yellow-500/20 rounded-full flex items-center justify-center mx-auto">
              <RefreshCw className="w-10 h-10 text-yellow-500" />
            </div>
            <h2 className="text-2xl font-bold">Payment Pending</h2>
            <button onClick={() => navigate(user ? "/history" : "/login")} className="px-6 py-3 bg-primary text-white rounded-xl font-medium">
              View History
            </button>
          </>
        )}
        
        {status === "error" && (
          <>
            <div className="w-20 h-20 bg-red-500/20 rounded-full flex items-center justify-center mx-auto">
              <X className="w-10 h-10 text-red-500" />
            </div>
            <h2 className="text-2xl font-bold">Something Went Wrong</h2>
            <button onClick={() => navigate(user ? "/" : "/login")} className="px-6 py-3 bg-primary text-white rounded-xl font-medium">
              Go Back
            </button>
          </>
        )}
      </motion.div>
    </div>
  );
};

export default PaymentCallbackPage;
