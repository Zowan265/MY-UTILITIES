"""
Simple in-memory sliding-window rate limiter (per client IP + route group).
"""
import time
from collections import defaultdict, deque
from starlette.middleware.base import BaseHTTPMiddleware
from starlette.requests import Request
from starlette.responses import JSONResponse

from utils.config import RATE_LIMIT_ENABLED, RATE_LIMIT_REQUESTS, RATE_LIMIT_WINDOW_SECONDS


class RateLimitMiddleware(BaseHTTPMiddleware):
    _buckets: dict[str, deque] = defaultdict(deque)

    ROUTE_LIMITS = {
        "/api/auth/login": (10, 300),
        "/api/auth/forgot-pin": (5, 1800),
        "/api/auth/reset-pin": (10, 1800),
        "/api/auth/resend-otp": (5, 1800),
        "/api/auth/register": (5, 3600),
        "/api/auth/verify-registration": (10, 3600),
        "/api/app-unlock": (10, 900),
    }

    def _client_ip(self, request: Request) -> str:
        forwarded = request.headers.get("x-forwarded-for")
        if forwarded:
            return forwarded.split(",")[0].strip()
        return request.client.host if request.client else "unknown"

    def _limit_for_path(self, path: str) -> tuple[int, int]:
        for prefix, limits in self.ROUTE_LIMITS.items():
            if path.startswith(prefix):
                return limits
        return RATE_LIMIT_REQUESTS, RATE_LIMIT_WINDOW_SECONDS

    def _is_allowed(self, key: str, max_requests: int, window_seconds: int) -> bool:
        now = time.time()
        bucket = self._buckets[key]
        cutoff = now - window_seconds
        while bucket and bucket[0] <= cutoff:
            bucket.popleft()
        if len(bucket) >= max_requests:
            return False
        bucket.append(now)
        return True

    async def dispatch(self, request: Request, call_next):
        if not RATE_LIMIT_ENABLED or request.method == "OPTIONS":
            return await call_next(request)

        max_requests, window_seconds = self._limit_for_path(request.url.path)
        key = f"{self._client_ip(request)}:{request.url.path}"
        if not self._is_allowed(key, max_requests, window_seconds):
            return JSONResponse(
                status_code=429,
                content={"detail": "Too many requests. Please try again later."},
                headers={"Retry-After": str(window_seconds)},
            )
        return await call_next(request)
