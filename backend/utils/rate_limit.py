"""
Lightweight in-memory rate limiting and brute-force lockout.

State is per-process. For a multi-worker / multi-instance deployment, back
these counters with Redis (REDIS_URL is already available in the environment)
so limits are shared. For a single-process deployment this provides effective
IP throttling and per-account lockout against PIN/OTP brute-force.
"""
from __future__ import annotations

import time
from collections import defaultdict, deque
from threading import Lock
from typing import Deque, Dict, List

from fastapi import HTTPException, Request

_hits: Dict[str, Deque[float]] = defaultdict(deque)
_failures: Dict[str, List[float]] = defaultdict(list)
_locked_until: Dict[str, float] = {}
_lock = Lock()


def client_ip(request: Request) -> str:
    """Best-effort client IP, honoring the first X-Forwarded-For hop."""
    fwd = request.headers.get("x-forwarded-for")
    if fwd:
        return fwd.split(",")[0].strip()
    return request.client.host if request.client else "unknown"


def try_acquire_rate(key: str, limit: int, window_seconds: int) -> int:
    """Sliding-window throttle for an arbitrary key.

    Returns 0 if allowed, otherwise seconds until the caller may retry.
    Does not raise — suitable for background WhatsApp handlers.
    """
    now = time.time()
    cutoff = now - window_seconds
    with _lock:
        dq = _hits[key]
        while dq and dq[0] < cutoff:
            dq.popleft()
        if len(dq) >= limit:
            return int(dq[0] + window_seconds - now) + 1
        dq.append(now)
        return 0


def enforce_ip_rate(request: Request, bucket: str, limit: int, window_seconds: int) -> None:
    """Sliding-window per-IP throttle. Raises HTTP 429 when exceeded."""
    key = f"{bucket}:{client_ip(request)}"
    now = time.time()
    cutoff = now - window_seconds
    with _lock:
        dq = _hits[key]
        while dq and dq[0] < cutoff:
            dq.popleft()
        if len(dq) >= limit:
            retry = int(dq[0] + window_seconds - now) + 1
            raise HTTPException(
                status_code=429,
                detail=f"Too many requests. Try again in {retry}s.",
                headers={"Retry-After": str(retry)},
            )
        dq.append(now)


def assert_not_locked(key: str) -> None:
    """Raise HTTP 429 if this key (e.g. account identifier) is locked out."""
    now = time.time()
    with _lock:
        until = _locked_until.get(key)
        if until and until > now:
            retry = int(until - now) + 1
            raise HTTPException(
                status_code=429,
                detail=f"Too many failed attempts. Try again in {retry}s.",
                headers={"Retry-After": str(retry)},
            )
        if until and until <= now:
            _locked_until.pop(key, None)


def register_failure(
    key: str,
    *,
    max_attempts: int = 5,
    window_seconds: int = 900,
    lockout_seconds: int = 900,
) -> None:
    """Record a failed attempt; lock the key after max_attempts within the window."""
    now = time.time()
    with _lock:
        arr = [t for t in _failures[key] if t > now - window_seconds]
        arr.append(now)
        _failures[key] = arr
        if len(arr) >= max_attempts:
            _locked_until[key] = now + lockout_seconds
            _failures[key] = []


def clear_failures(key: str) -> None:
    """Reset counters after a successful attempt."""
    with _lock:
        _failures.pop(key, None)
        _locked_until.pop(key, None)
