/**
 * Gradient brand mark for auth screens (replaces electricity bolt icon).
 */
export const APP_BRAND_NAME = 'SMARTPAY UTILITIES';

export function AppBrandLogo({ banner = false, className = '' }) {
  const inner = (
    <div className="text-center leading-tight">
      <div
        className={`font-extrabold text-white tracking-wide ${
          banner ? 'text-[22px]' : 'text-lg'
        }`}
      >
        SMARTPAY
      </div>
      <div
        className={`font-semibold text-white/95 tracking-[0.2em] ${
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
        className={`w-full rounded-2xl bg-gradient-to-r from-primary to-purple-500 shadow-lg shadow-primary/30 py-7 px-4 flex items-center justify-center ${className}`}
      >
        {inner}
      </div>
    );
  }

  return (
    <div
      className={`w-20 h-20 rounded-2xl bg-gradient-to-br from-primary to-purple-500 shadow-lg shadow-primary/30 flex items-center justify-center mx-auto ${className}`}
    >
      {inner}
    </div>
  );
}

export default AppBrandLogo;