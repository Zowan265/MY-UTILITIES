"""
Starlette middleware: require app unlock token on protected API routes.
"""
from starlette.middleware.base import BaseHTTPMiddleware
from starlette.requests import Request
from starlette.responses import JSONResponse

from utils.app_guard import APP_GUARD_ENABLED, require_app_unlock


class AppGuardMiddleware(BaseHTTPMiddleware):
    async def dispatch(self, request: Request, call_next):
        if not APP_GUARD_ENABLED:
            return await call_next(request)
        # Browsers send OPTIONS before cross-origin admin calls; do not require unlock on preflight.
        if request.method == "OPTIONS":
            return await call_next(request)
        try:
            require_app_unlock(request)
        except Exception as exc:
            status = getattr(exc, "status_code", 403)
            detail = getattr(exc, "detail", "Application locked")
            return JSONResponse(status_code=status, content={"detail": detail})
        return await call_next(request)
