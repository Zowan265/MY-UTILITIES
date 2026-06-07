"""
Structured request logging and basic 5xx alerting hooks.
"""
import json
import logging
import time
from datetime import datetime, timezone

from starlette.middleware.base import BaseHTTPMiddleware
from starlette.requests import Request

from utils.config import ALERT_WEBHOOK_URL, LOG_JSON

logger = logging.getLogger("api.access")
alert_logger = logging.getLogger("api.alerts")


class RequestLoggingMiddleware(BaseHTTPMiddleware):
    async def dispatch(self, request: Request, call_next):
        start = time.perf_counter()
        status_code = 500
        try:
            response = await call_next(request)
            status_code = response.status_code
            return response
        finally:
            duration_ms = round((time.perf_counter() - start) * 1000, 2)
            client_ip = request.headers.get("x-forwarded-for", request.client.host if request.client else "-")
            payload = {
                "ts": datetime.now(timezone.utc).isoformat(),
                "method": request.method,
                "path": request.url.path,
                "status": status_code,
                "duration_ms": duration_ms,
                "client_ip": client_ip.split(",")[0].strip() if client_ip else "-",
            }
            if LOG_JSON:
                logger.info(json.dumps(payload))
            else:
                logger.info(
                    "%s %s -> %s (%sms)",
                    payload["method"],
                    payload["path"],
                    payload["status"],
                    payload["duration_ms"],
                )
            if status_code >= 500:
                alert_logger.error("server_error: %s", json.dumps(payload))
                if ALERT_WEBHOOK_URL:
                    # Fire-and-forget hook point for Slack/PagerDuty/etc.
                    alert_logger.info("alert_webhook=%s payload=%s", ALERT_WEBHOOK_URL, json.dumps(payload))
