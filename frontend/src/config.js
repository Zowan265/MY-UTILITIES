/**
 * Central API configuration for utilities.mw
 */
const backendUrl = process.env.REACT_APP_BACKEND_URL;

if (process.env.NODE_ENV === 'production' && !backendUrl) {
  throw new Error(
    'REACT_APP_BACKEND_URL is required for production builds. ' +
    'Example: REACT_APP_BACKEND_URL=https://utilities.mw npm run build'
  );
}

export const BACKEND_URL = backendUrl || 'http://localhost:8001';
export const API_URL = `${BACKEND_URL}/api`;
export const SITE_URL = 'https://utilities.mw';

export const ALLOW_DEV_OTP =
  process.env.REACT_APP_ALLOW_DEV_OTP === 'true' ||
  process.env.NODE_ENV !== 'production';
