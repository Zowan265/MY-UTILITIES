import React, { createContext, useContext, useState, useEffect, useCallback } from 'react';
import { API_URL } from '../config';

const AppLockContext = createContext(null);
const STORAGE_KEY = 'app_unlock_token';
const STORAGE_EXPIRY_KEY = 'app_unlock_expires_at';

export const useAppLock = () => {
  const context = useContext(AppLockContext);
  if (!context) {
    throw new Error('useAppLock must be used within AppLockProvider');
  }
  return context;
};

export const getStoredUnlockToken = () => sessionStorage.getItem(STORAGE_KEY);

export const AppLockProvider = ({ children }) => {
  const [unlocked, setUnlocked] = useState(false);
  const [guardEnabled, setGuardEnabled] = useState(false);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState(null);
  const [unlocking, setUnlocking] = useState(false);

  const checkStatus = useCallback(async () => {
    try {
      const res = await fetch(`${API_URL}/app/status`, { credentials: 'omit' });
      const data = await res.json();
      setGuardEnabled(Boolean(data.requires_unlock));
      if (!data.requires_unlock) {
        setUnlocked(true);
        return;
      }
      const token = sessionStorage.getItem(STORAGE_KEY);
      const expiresAt = sessionStorage.getItem(STORAGE_EXPIRY_KEY);
      if (token && expiresAt && new Date(expiresAt) > new Date()) {
        setUnlocked(true);
      } else {
        sessionStorage.removeItem(STORAGE_KEY);
        sessionStorage.removeItem(STORAGE_EXPIRY_KEY);
        setUnlocked(false);
      }
    } catch {
      setGuardEnabled(false);
      setUnlocked(true);
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    checkStatus();
  }, [checkStatus]);

  const unlock = async (passphrase) => {
    setUnlocking(true);
    setError(null);
    try {
      const res = await fetch(`${API_URL}/app/unlock`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ passphrase: passphrase.trim() }),
      });
      const data = await res.json();
      if (!res.ok) {
        setError(data.detail || 'Invalid security passphrase');
        return false;
      }
      const minutes = data.expires_in_minutes || 480;
      const expiresAt = new Date(Date.now() + minutes * 60 * 1000).toISOString();
      sessionStorage.setItem(STORAGE_KEY, data.unlock_token);
      sessionStorage.setItem(STORAGE_EXPIRY_KEY, expiresAt);
      setUnlocked(true);
      return true;
    } catch {
      setError('Could not reach the server. Check your connection.');
      return false;
    } finally {
      setUnlocking(false);
    }
  };

  const lock = () => {
    sessionStorage.removeItem(STORAGE_KEY);
    sessionStorage.removeItem(STORAGE_EXPIRY_KEY);
    setUnlocked(false);
  };

  return (
    <AppLockContext.Provider
      value={{
        unlocked,
        guardEnabled,
        loading,
        error,
        unlocking,
        unlock,
        lock,
        checkStatus,
      }}
    >
      {children}
    </AppLockContext.Provider>
  );
};

export default AppLockProvider;
