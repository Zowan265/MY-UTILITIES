/**
 * Brand mark for auth screens, built from the real SmartPay Utilities app icon.
 */
import appIcon from '../assets/brand/app-icon.png';

export const APP_BRAND_NAME = 'SMARTPAY UTILITIES';

export function AppBrandLogo({ banner = false, className = '' }) {
  const inner = (
    <div className="text-center leading-tight">
      <div
        className={`font-extrabold text-[#0F2E2B] tracking-wide ${
          banner ? 'text-[22px]' : 'text-lg'
        }`}
      >
        SMARTPAY
      </div>
      <div
        className={`font-semibold text-[#0F2E2B]/80 tracking-[0.2em] ${
          banner ? 'text-lg mt-0.5' : 'text-sm mt-0.5'
        }`}
      >
        UTILITIES
      </div>
    </div>
  );

  if (banner) {
    return (
      <div
        className={`w-full rounded-2xl bg-gradient-to-r from-[#99E1D9] to-[#C9EDE9] shadow-lg shadow-[#99E1D9]/40 py-6 px-4 flex items-center justify-center gap-4 ${className}`}
      >
        <img src={appIcon} alt="SmartPay Utilities" className="w-14 h-14 rounded-2xl shrink-0" />
        {inner}
      </div>
    );
  }

  return (
    <div className={`flex flex-col items-center gap-2 mx-auto ${className}`}>
      <img src={appIcon} alt="SmartPay Utilities" className="w-20 h-20 rounded-2xl shadow-lg shadow-primary/30" />
    </div>
  );
}

export default AppBrandLogo;