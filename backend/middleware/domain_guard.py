"""
Restrict API traffic to configured site domains in production.
"""
from urllib.parse import urlparse

from starlette.middleware.base import BaseHTTPMiddleware
from starlette.requests import Request
from starlette.responses import JSONResponse

from utils.config import ALLOWED_HOSTS, IS_PRODUCTION, SITE_DOMAIN

# Webhooks and health checks must work without browser Origin headers.
PUBLIC_API_PREFIXES = (
    "/api/health",
    "/api/webhook/",
    "/api/transactions/status/",
    "/api/paychangu/",
)


class DomainGuardMiddleware(BaseHTTPMiddleware):
    async def dispatch(self, request: Request, call_next):
        if not IS_PRODUCTION:
            return await call_next(request)

        host = (request.headers.get("host") or "").split(":")[0].lower()
        if ALLOWED_HOSTS and host and host not in ALLOWED_HOSTS:
            return JSONResponse(status_code=403, content={"detail": "Host not allowed"})

        path = request.url.path
        if any(path.startswith(prefix) for prefix in PUBLIC_API_PREFIXES):
            return await call_next(request)

        if not path.startswith("/api/"):
            return await call_next(request)

        origin = request.headers.get("origin")
        referer = request.headers.get("referer")
        if not origin and not referer:
            return await call_next(request)

        allowed_origins = {f"https://{SITE_DOMAIN}", f"https://www.{SITE_DOMAIN}"}
        for header_value in (origin, referer):
            if not header_value:
                continue
            parsed = urlparse(header_value)
            candidate = f"{parsed.scheme}://{parsed.netloc}".lower()
            if candidate in allowed_origins:
                return await call_next(request)

        return JSONResponse(status_code=403, content={"detail": "Cross-origin request not allowed"})
