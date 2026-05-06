/**
 * Transaction Item Component
 */
import React, { useState } from 'react';
import { Zap, Tv, Droplets, Copy, Download, Loader2 } from 'lucide-react';
import axios from 'axios';
import { toast } from 'sonner';

const BACKEND_URL = process.env.REACT_APP_BACKEND_URL;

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
      const token = localStorage.getItem("auth_token");
      const response = await axios.get(`${BACKEND_URL}/api/transactions/${transaction.id}/receipt`, {
        responseType: 'blob',
        headers: { Authorization: `Bearer ${token}` }
      });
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

export default TransactionItem;
