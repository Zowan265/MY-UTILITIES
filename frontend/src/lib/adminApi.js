/**
 * Headers for admin API calls (includes optional app unlock token).
 */
export function getAdminApiHeaders(authToken, extra = {}) {
  const headers = {
    Authorization: `Bearer ${authToken}`,
    ...extra,
  };
  const unlockToken = sessionStorage.getItem('app_unlock_token');
  if (unlockToken) {
    headers['X-App-Unlock-Token'] = unlockToken;
  }
  return headers;
}
