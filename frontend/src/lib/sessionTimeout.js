const TIMEOUT_MINUTES_KEY = "session_timeout_minutes";
const LAST_ACTIVITY_KEY = "session_last_activity_ms";
export const DEFAULT_TIMEOUT_MINUTES = 5;

export function getTimeoutMinutes() {
  const stored = localStorage.getItem(TIMEOUT_MINUTES_KEY);
  const parsed = stored ? parseInt(stored, 10) : NaN;
  return Number.isFinite(parsed) && parsed > 0
    ? parsed
    : DEFAULT_TIMEOUT_MINUTES;
}

export function setTimeoutMinutes(minutes) {
  localStorage.setItem(TIMEOUT_MINUTES_KEY, String(minutes));
}

export function recordActivity() {
  localStorage.setItem(LAST_ACTIVITY_KEY, String(Date.now()));
}

export function clearLastActivity() {
  localStorage.removeItem(LAST_ACTIVITY_KEY);
}

export function bootstrapActivityIfMissing() {
  if (!localStorage.getItem(LAST_ACTIVITY_KEY)) {
    recordActivity();
  }
}

export function isSessionExpired() {
  const lastRaw = localStorage.getItem(LAST_ACTIVITY_KEY);
  if (!lastRaw) return false;

  const lastMs = parseInt(lastRaw, 10);
  if (!Number.isFinite(lastMs)) return false;

  const elapsedMs = Date.now() - lastMs;
  return elapsedMs > getTimeoutMinutes() * 60 * 1000;
}
