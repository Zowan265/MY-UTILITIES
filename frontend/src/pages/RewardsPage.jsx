import React, { useState, useEffect } from "react";
import { motion } from "framer-motion";
import { toast } from "sonner";
import axios from "axios";
import { 
  Gift, Trophy, Star, Users, ChevronRight, Copy, Share2,
  Medal, Crown, Target, Sparkles, RefreshCw, Award
} from "lucide-react";

const API_URL = process.env.REACT_APP_BACKEND_URL;

export default function RewardsPage() {
  const [summary, setSummary] = useState(null);
  const [achievements, setAchievements] = useState([]);
  const [leaderboard, setLeaderboard] = useState([]);
  const [history, setHistory] = useState([]);
  const [loading, setLoading] = useState(true);
  const [activeTab, setActiveTab] = useState("overview");
  const [showRedeem, setShowRedeem] = useState(false);
  const [redeemPoints, setRedeemPoints] = useState("");
  const [redeemType, setRedeemType] = useState("cash");
  const [processing, setProcessing] = useState(false);

  const token = localStorage.getItem("token");
  const headers = { Authorization: `Bearer ${token}` };

  useEffect(() => {
    fetchData();
  }, []);

  const fetchData = async () => {
    try {
      const [summaryRes, achievementsRes, leaderboardRes, historyRes] = await Promise.all([
        axios.get(`${API_URL}/api/rewards/summary`, { headers }),
        axios.get(`${API_URL}/api/rewards/achievements`, { headers }),
        axios.get(`${API_URL}/api/rewards/leaderboard?limit=10`, { headers }),
        axios.get(`${API_URL}/api/rewards/points-history?limit=20`, { headers })
      ]);
      setSummary(summaryRes.data);
      setAchievements(achievementsRes.data);
      setLeaderboard(leaderboardRes.data);
      setHistory(historyRes.data);
    } catch (error) {
      toast.error("Failed to load rewards");
    } finally {
      setLoading(false);
    }
  };

  const copyReferralCode = () => {
    navigator.clipboard.writeText(summary?.referral_code || "");
    toast.success("Referral code copied!");
  };

  const shareReferral = () => {
    if (navigator.share) {
      navigator.share({
        title: "Join SmartPay",
        text: `Use my referral code ${summary?.referral_code} to get bonus points!`,
        url: window.location.origin
      });
    } else {
      copyReferralCode();
    }
  };

  const handleRedeem = async (e) => {
    e.preventDefault();
    const points = parseInt(redeemPoints);
    if (!points || points < 100) {
      toast.error("Minimum redemption is 100 points");
      return;
    }
    if (points > (summary?.points || 0)) {
      toast.error("Insufficient points");
      return;
    }
    setProcessing(true);
    try {
      const res = await axios.post(`${API_URL}/api/rewards/redeem`, {
        points,
        redemption_type: redeemType
      }, { headers });
      toast.success(`Redeemed ${points} points for MWK ${res.data.value_mwk.toLocaleString()}!`);
      setShowRedeem(false);
      setRedeemPoints("");
      fetchData();
    } catch (error) {
      toast.error(error.response?.data?.detail || "Redemption failed");
    } finally {
      setProcessing(false);
    }
  };

  if (loading) {
    return (
      <div className="flex items-center justify-center min-h-[60vh]">
        <RefreshCw className="w-8 h-8 animate-spin text-purple-500" />
      </div>
    );
  }

  return (
    <div className="max-w-2xl mx-auto p-4 space-y-6" data-testid="rewards-page">
      {/* Points Summary Card */}
      <motion.div
        initial={{ opacity: 0, y: 20 }}
        animate={{ opacity: 1, y: 0 }}
        className="bg-gradient-to-br from-purple-600 to-pink-600 rounded-2xl p-6 text-white shadow-xl"
      >
        <div className="flex items-center gap-3 mb-4">
          <div className="p-3 bg-white/20 rounded-full">
            <Gift className="w-6 h-6" />
          </div>
          <div>
            <p className="text-sm text-purple-100">Your Points</p>
            <h2 className="text-3xl font-bold" data-testid="total-points">
              {summary?.points?.toLocaleString() || "0"}
            </h2>
          </div>
        </div>
        
        <div className="flex items-center justify-between text-sm mb-4">
          <div>
            <span className="text-purple-200">Worth </span>
            <span className="font-semibold">MWK {summary?.points_value_mwk?.toLocaleString() || "0"}</span>
          </div>
          <div className="text-purple-200">
            {summary?.total_earned_points?.toLocaleString() || "0"} lifetime points
          </div>
        </div>

        <button
          onClick={() => setShowRedeem(true)}
          disabled={!summary?.points || summary.points < 100}
          className="w-full bg-white/20 hover:bg-white/30 disabled:opacity-50 rounded-xl py-3 flex items-center justify-center gap-2 transition-colors"
          data-testid="redeem-btn"
        >
          <Sparkles className="w-5 h-5" />
          Redeem Points
        </button>
      </motion.div>

      {/* Referral Card */}
      <div className="bg-white dark:bg-gray-800 rounded-xl p-4 shadow-sm border border-gray-200 dark:border-gray-700">
        <div className="flex items-center justify-between mb-3">
          <h3 className="font-semibold text-gray-900 dark:text-white flex items-center gap-2">
            <Users className="w-5 h-5 text-blue-500" />
            Referral Program
          </h3>
          <span className="text-sm text-green-600 font-medium">+500 pts/referral</span>
        </div>
        
        <div className="flex items-center gap-2 mb-3">
          <div className="flex-1 bg-gray-100 dark:bg-gray-700 rounded-lg px-4 py-2 font-mono text-lg text-center" data-testid="referral-code">
            {summary?.referral_code || "---"}
          </div>
          <button
            onClick={copyReferralCode}
            className="p-2 bg-gray-100 dark:bg-gray-700 rounded-lg hover:bg-gray-200 dark:hover:bg-gray-600"
          >
            <Copy className="w-5 h-5 text-gray-600 dark:text-gray-300" />
          </button>
          <button
            onClick={shareReferral}
            className="p-2 bg-blue-100 dark:bg-blue-900 rounded-lg hover:bg-blue-200 dark:hover:bg-blue-800"
          >
            <Share2 className="w-5 h-5 text-blue-600" />
          </button>
        </div>
        
        <div className="flex justify-between text-sm text-gray-600 dark:text-gray-400">
          <span>{summary?.completed_referrals || 0} successful referrals</span>
          <span className="text-green-600">+{summary?.referral_earnings || 0} pts earned</span>
        </div>
      </div>

      {/* Tabs */}
      <div className="flex gap-2 overflow-x-auto pb-2">
        {[
          { id: "overview", label: "Overview", icon: Star },
          { id: "achievements", label: "Achievements", icon: Trophy },
          { id: "leaderboard", label: "Leaderboard", icon: Crown },
          { id: "history", label: "History", icon: Gift }
        ].map((tab) => (
          <button
            key={tab.id}
            onClick={() => setActiveTab(tab.id)}
            className={`flex items-center gap-2 px-4 py-2 rounded-xl text-sm font-medium whitespace-nowrap transition-colors ${
              activeTab === tab.id
                ? "bg-purple-600 text-white"
                : "bg-gray-100 dark:bg-gray-800 text-gray-700 dark:text-gray-300 hover:bg-gray-200 dark:hover:bg-gray-700"
            }`}
          >
            <tab.icon className="w-4 h-4" />
            {tab.label}
          </button>
        ))}
      </div>

      {/* Tab Content */}
      {activeTab === "overview" && (
        <div className="grid grid-cols-2 gap-4">
          <div className="bg-white dark:bg-gray-800 rounded-xl p-4 shadow-sm border border-gray-200 dark:border-gray-700">
            <Trophy className="w-8 h-8 text-yellow-500 mb-2" />
            <p className="text-2xl font-bold text-gray-900 dark:text-white">
              {summary?.achievements_earned || 0}/{summary?.achievements_total || 0}
            </p>
            <p className="text-sm text-gray-500">Achievements</p>
          </div>
          <div className="bg-white dark:bg-gray-800 rounded-xl p-4 shadow-sm border border-gray-200 dark:border-gray-700">
            <Target className="w-8 h-8 text-green-500 mb-2" />
            <p className="text-2xl font-bold text-gray-900 dark:text-white">
              {summary?.points_per_100_mwk || 2}%
            </p>
            <p className="text-sm text-gray-500">Rewards Rate</p>
          </div>
        </div>
      )}

      {activeTab === "achievements" && (
        <div className="space-y-3">
          {achievements.map((achievement) => (
            <div
              key={achievement.id}
              className={`flex items-center gap-4 p-4 rounded-xl border ${
                achievement.earned
                  ? "bg-green-50 dark:bg-green-900/20 border-green-200 dark:border-green-800"
                  : "bg-white dark:bg-gray-800 border-gray-200 dark:border-gray-700"
              }`}
            >
              <div className="text-3xl">{achievement.icon}</div>
              <div className="flex-1">
                <p className={`font-semibold ${achievement.earned ? "text-green-700 dark:text-green-300" : "text-gray-900 dark:text-white"}`}>
                  {achievement.name}
                </p>
                <p className="text-sm text-gray-500">{achievement.description}</p>
              </div>
              <div className="text-right">
                <p className={`font-bold ${achievement.earned ? "text-green-600" : "text-gray-400"}`}>
                  +{achievement.points}
                </p>
                {achievement.earned && (
                  <p className="text-xs text-green-600">Earned!</p>
                )}
              </div>
            </div>
          ))}
        </div>
      )}

      {activeTab === "leaderboard" && (
        <div className="bg-white dark:bg-gray-800 rounded-xl shadow-sm border border-gray-200 dark:border-gray-700 overflow-hidden">
          {leaderboard.map((user, index) => (
            <div
              key={user.user_id}
              className={`flex items-center gap-4 p-4 ${index !== leaderboard.length - 1 ? "border-b border-gray-200 dark:border-gray-700" : ""}`}
            >
              <div className={`w-8 h-8 rounded-full flex items-center justify-center font-bold ${
                index === 0 ? "bg-yellow-400 text-yellow-900" :
                index === 1 ? "bg-gray-300 text-gray-700" :
                index === 2 ? "bg-orange-400 text-orange-900" :
                "bg-gray-100 dark:bg-gray-700 text-gray-600 dark:text-gray-300"
              }`}>
                {index + 1}
              </div>
              <div className="flex-1">
                <p className="font-medium text-gray-900 dark:text-white">{user.full_name}</p>
                <p className="text-xs text-gray-500">Level {user.level || 0}</p>
              </div>
              <div className="text-right">
                <p className="font-bold text-purple-600">{user.points?.toLocaleString()}</p>
                <p className="text-xs text-gray-500">points</p>
              </div>
            </div>
          ))}
        </div>
      )}

      {activeTab === "history" && (
        <div className="space-y-2">
          {history.length === 0 ? (
            <div className="text-center py-8 text-gray-500">
              <Gift className="w-12 h-12 mx-auto mb-3 opacity-50" />
              <p>No points history yet</p>
            </div>
          ) : (
            history.map((item) => (
              <div
                key={item.id}
                className="flex items-center justify-between p-4 bg-white dark:bg-gray-800 rounded-xl border border-gray-200 dark:border-gray-700"
              >
                <div>
                  <p className="font-medium text-gray-900 dark:text-white text-sm">{item.description}</p>
                  <p className="text-xs text-gray-500">{new Date(item.created_at).toLocaleDateString()}</p>
                </div>
                <p className={`font-bold ${item.points > 0 ? "text-green-600" : "text-red-600"}`}>
                  {item.points > 0 ? "+" : ""}{item.points}
                </p>
              </div>
            ))
          )}
        </div>
      )}

      {/* Redeem Modal */}
      {showRedeem && (
        <div className="fixed inset-0 bg-black/50 flex items-center justify-center z-50 p-4">
          <motion.div
            initial={{ opacity: 0, scale: 0.9 }}
            animate={{ opacity: 1, scale: 1 }}
            className="bg-white dark:bg-gray-800 rounded-2xl p-6 w-full max-w-md"
          >
            <h3 className="text-xl font-bold text-gray-900 dark:text-white mb-4 flex items-center gap-2">
              <Sparkles className="w-6 h-6 text-purple-500" />
              Redeem Points
            </h3>
            <form onSubmit={handleRedeem} className="space-y-4">
              <div>
                <label className="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-1">
                  Points to Redeem (Available: {summary?.points?.toLocaleString()})
                </label>
                <input
                  type="number"
                  value={redeemPoints}
                  onChange={(e) => setRedeemPoints(e.target.value)}
                  placeholder="Enter points"
                  min="100"
                  max={summary?.points || 0}
                  className="w-full px-4 py-3 rounded-xl border border-gray-300 dark:border-gray-600 bg-white dark:bg-gray-700 text-gray-900 dark:text-white"
                  data-testid="redeem-points-input"
                />
              </div>

              <div>
                <label className="block text-sm font-medium text-gray-700 dark:text-gray-300 mb-2">Redeem As</label>
                <div className="grid grid-cols-2 gap-3">
                  <button
                    type="button"
                    onClick={() => setRedeemType("cash")}
                    className={`p-3 rounded-xl border-2 text-center ${
                      redeemType === "cash"
                        ? "border-purple-600 bg-purple-50 dark:bg-purple-900/30"
                        : "border-gray-200 dark:border-gray-700"
                    }`}
                  >
                    <p className="font-medium text-gray-900 dark:text-white">Wallet Cash</p>
                    <p className="text-xs text-gray-500">Add to balance</p>
                  </button>
                  <button
                    type="button"
                    onClick={() => setRedeemType("discount")}
                    className={`p-3 rounded-xl border-2 text-center ${
                      redeemType === "discount"
                        ? "border-purple-600 bg-purple-50 dark:bg-purple-900/30"
                        : "border-gray-200 dark:border-gray-700"
                    }`}
                  >
                    <p className="font-medium text-gray-900 dark:text-white">Discount Code</p>
                    <p className="text-xs text-gray-500">Use on payments</p>
                  </button>
                </div>
              </div>

              {redeemPoints && parseInt(redeemPoints) >= 100 && (
                <div className="bg-purple-50 dark:bg-purple-900/30 rounded-xl p-4">
                  <div className="flex justify-between text-sm">
                    <span className="text-gray-600 dark:text-gray-400">Points</span>
                    <span className="text-gray-900 dark:text-white">{parseInt(redeemPoints).toLocaleString()}</span>
                  </div>
                  <div className="flex justify-between font-bold mt-2 pt-2 border-t border-purple-200 dark:border-purple-700">
                    <span className="text-gray-900 dark:text-white">You'll Receive</span>
                    <span className="text-purple-600">MWK {(parseInt(redeemPoints) * 0.5).toLocaleString()}</span>
                  </div>
                </div>
              )}

              <div className="flex gap-3">
                <button
                  type="button"
                  onClick={() => setShowRedeem(false)}
                  className="flex-1 py-3 rounded-xl border border-gray-300 dark:border-gray-600 text-gray-700 dark:text-gray-300"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={processing}
                  className="flex-1 py-3 rounded-xl bg-purple-600 text-white hover:bg-purple-700 disabled:opacity-50"
                  data-testid="confirm-redeem"
                >
                  {processing ? "Processing..." : "Redeem"}
                </button>
              </div>
            </form>
          </motion.div>
        </div>
      )}
    </div>
  );
}
