import React, { useRef } from 'react';
import { motion, useMotionValue, useSpring, useTransform } from 'framer-motion';
import { Zap, Droplets, Tv } from 'lucide-react';

/**
 * Interactive 3D phone mockup with mouse-tilt and floating accents.
 */
export default function PhoneMockup3D({
  firstName,
  balance,
  transactions = [],
  onActionClick,
}) {
  const ref = useRef(null);
  const rotateX = useMotionValue(0);
  const rotateY = useMotionValue(0);
  const springX = useSpring(rotateX, { stiffness: 180, damping: 22 });
  const springY = useSpring(rotateY, { stiffness: 180, damping: 22 });
  const shadowX = useTransform(springY, [-12, 12], [24, -24]);
  const shadowY = useTransform(springX, [-8, 8], [-16, 16]);

  const handleMove = (e) => {
    if (!ref.current) return;
    const rect = ref.current.getBoundingClientRect();
    const cx = rect.left + rect.width / 2;
    const cy = rect.top + rect.height / 2;
    const dx = (e.clientX - cx) / (rect.width / 2);
    const dy = (e.clientY - cy) / (rect.height / 2);
    rotateY.set(dx * 14);
    rotateX.set(-dy * 10);
  };

  const handleLeave = () => {
    rotateX.set(0);
    rotateY.set(0);
  };

  const quickActions = [
    { icon: Zap, label: 'Electricity', provider: 'ESCOM' },
    { icon: Droplets, label: 'Water', provider: 'LWB' },
    { icon: Tv, label: 'TV', provider: 'DSTV' },
  ];

  return (
    <div
      ref={ref}
      className="relative perspective-3d w-full flex justify-center lg:justify-end py-8"
      onMouseMove={handleMove}
      onMouseLeave={handleLeave}
    >
      {/* Ambient glow */}
      <motion.div
        className="absolute w-72 h-72 rounded-full bg-primary/20 blur-3xl"
        style={{ x: shadowX, y: shadowY }}
        aria-hidden
      />

      {/* Floating accent cards */}
      <motion.div
        className="absolute -left-4 top-16 hidden lg:flex items-center gap-2 bg-card border border-border/50 rounded-xl px-4 py-3 shadow-lg animate-float"
        style={{ rotateZ: -6 }}
        initial={{ opacity: 0, x: -20 }}
        animate={{ opacity: 1, x: 0 }}
        transition={{ delay: 0.5 }}
      >
        <div className="w-8 h-8 bg-yellow-500/20 rounded-lg flex items-center justify-center">
          <Zap className="w-4 h-4 text-yellow-500" />
        </div>
        <div>
          <p className="text-xs text-muted-foreground">Token delivered</p>
          <p className="text-sm font-semibold">Instant</p>
        </div>
      </motion.div>

      <motion.div
        className="absolute -right-2 bottom-24 hidden lg:flex items-center gap-2 bg-card border border-border/50 rounded-xl px-4 py-3 shadow-lg animate-float-delayed"
        style={{ rotateZ: 4 }}
        initial={{ opacity: 0, x: 20 }}
        animate={{ opacity: 1, x: 0 }}
        transition={{ delay: 0.7 }}
      >
        <div className="w-8 h-8 bg-emerald-500/20 rounded-lg flex items-center justify-center">
          <span className="text-emerald-500 text-xs font-bold">✓</span>
        </div>
        <div>
          <p className="text-xs text-muted-foreground">Payment</p>
          <p className="text-sm font-semibold">Secure</p>
        </div>
      </motion.div>

      <motion.div
        className="preserve-3d w-72 sm:w-80"
        style={{
          rotateX: springX,
          rotateY: springY,
          transformPerspective: 1200,
        }}
        initial={{ opacity: 0, scale: 0.9, rotateY: -8 }}
        animate={{ opacity: 1, scale: 1, rotateY: 0 }}
        transition={{ duration: 0.7, ease: 'easeOut' }}
      >
        <div className="bg-gray-900 rounded-[3rem] p-3 shadow-2xl">
          <div className="welcome-card-gradient rounded-[2.5rem] p-6 min-h-[500px]">
            <div className="text-center text-white mb-6">
              <p className="text-sm opacity-80">
                {firstName ? `Welcome, ${firstName}` : 'Welcome back'}
              </p>
              <p className="text-3xl font-bold balance-display mt-1">{balance}</p>
            </div>

            <div className="grid grid-cols-3 gap-3 mb-6">
              {quickActions.map((action, i) => (
                <button
                  key={i}
                  type="button"
                  onClick={() => onActionClick?.(action.provider)}
                  className="bg-white/20 backdrop-blur rounded-2xl p-3 text-center text-white transition-all hover:bg-white/30 focus:outline-none focus:ring-2 focus:ring-white/50 cursor-pointer"
                >
                  <action.icon className="w-6 h-6 mx-auto mb-1" />
                  <span className="text-xs">{action.label}</span>
                </button>
              ))}
            </div>

            <div className="bg-white/10 backdrop-blur rounded-2xl p-4">
              <p className="text-white/70 text-sm mb-3">Recent Transactions</p>
              {transactions.map((tx, i) => (
                <div
                  key={i}
                  className="flex items-center justify-between py-2 border-b border-white/10 last:border-0"
                >
                  <div className="flex items-center gap-3">
                    <div className="w-9 h-9 bg-white/20 rounded-xl flex items-center justify-center">
                      <tx.icon className="w-4 h-4 text-white" />
                    </div>
                    <div className="text-white">
                      <p className="text-sm font-medium">{tx.name}</p>
                      <p className="text-xs opacity-70">{tx.time}</p>
                    </div>
                  </div>
                  <span className="text-white font-semibold text-sm">{tx.amount}</span>
                </div>
              ))}
            </div>
          </div>
        </div>
      </motion.div>

      <motion.div
        className="absolute -top-2 -right-2 w-16 h-16 bg-yellow-400 rounded-2xl flex items-center justify-center shadow-lg"
        animate={{ y: [0, -8, 0] }}
        transition={{ duration: 4, repeat: Infinity, ease: 'easeInOut' }}
      >
        <Zap className="w-8 h-8 text-yellow-900" />
      </motion.div>
    </div>
  );
}
