"""
Configuration settings for the API
"""
import os
import sys
from pathlib import Path
from dotenv import load_dotenv

ROOT_DIR = Path(__file__).parent.parent
load_dotenv(ROOT_DIR / '.env')

# Environment
ENV = os.environ.get('ENV', os.environ.get('NODE_ENV', 'development')).lower()
IS_PRODUCTION = ENV in ('production', 'prod')

# Site (utilities.mw) — public URL; business email matches PayChangu merchant profile
SITE_DOMAIN = os.environ.get('SITE_DOMAIN', 'utilities.mw')
SITE_DISPLAY_NAME = os.environ.get('SITE_DISPLAY_NAME', 'Utilities MW')
BUSINESS_EMAIL = os.environ.get(
    'BUSINESS_EMAIL', 'info.utilities.mw@gmail.com'
).strip().lower()
DEFAULT_SITE_URL = f"https://{SITE_DOMAIN}"


def _normalize_url(url: str, *, dev_default_port: str | None = None) -> str:
    """Fix common local misconfig (http://localhost without port)."""
    u = (url or "").strip().rstrip("/")
    if not u:
        return u
    if not IS_PRODUCTION and dev_default_port:
        bare = u.replace("https://", "http://")
        if bare in ("http://localhost", "http://127.0.0.1"):
            return f"{bare}:{dev_default_port}"
    return u


FRONTEND_URL = _normalize_url(
    os.environ.get('FRONTEND_URL', DEFAULT_SITE_URL if IS_PRODUCTION else 'http://localhost:3000'),
    dev_default_port="3000",
)
BACKEND_URL = _normalize_url(
    os.environ.get('BACKEND_URL', FRONTEND_URL if not IS_PRODUCTION else DEFAULT_SITE_URL),
    dev_default_port="8001",
)

# JWT Config
_DEFAULT_JWT_SECRETS = {
    'myutilities_secret_key_2024',
    'your-secret-key-change-in-production',
    'change-me-before-production',
}
JWT_SECRET = os.environ.get('JWT_SECRET', 'myutilities_secret_key_2024')
JWT_ALGORITHM = "HS256"
JWT_EXPIRATION_HOURS = 24 * 7  # 7 days

# Field encryption (PII / account numbers at rest)
FIELD_ENCRYPTION_KEY = os.environ.get('FIELD_ENCRYPTION_KEY', '').strip() or None
LOOKUP_PEPPER = os.environ.get('LOOKUP_PEPPER', '').strip() or None

# App-wide master passphrase (32-word) — gates API before user login
APP_GUARD_ENABLED = os.environ.get('APP_GUARD_ENABLED', 'true' if IS_PRODUCTION else 'false').lower() == 'true'
APP_MASTER_PASSWORD_HASH = os.environ.get('APP_MASTER_PASSWORD_HASH', '').strip() or None
APP_UNLOCK_EXPIRATION_MINUTES = int(os.environ.get('APP_UNLOCK_EXPIRATION_MINUTES', '480'))  # 8 hours

# Dev-only features
ALLOW_DEV_OTP = os.environ.get('ALLOW_DEV_OTP', 'false' if IS_PRODUCTION else 'true').lower() == 'true'
ENABLE_FLUTTER_FILE_SERVE = os.environ.get(
    'ENABLE_FLUTTER_FILE_SERVE', 'false' if IS_PRODUCTION else 'true'
).lower() == 'true'
ENABLE_API_DOCS = os.environ.get('ENABLE_API_DOCS', 'false' if IS_PRODUCTION else 'true').lower() == 'true'

# When true, production startup requires PayChangu + SMTP (set after you have credentials)
REQUIRE_INTEGRATIONS = os.environ.get('REQUIRE_INTEGRATIONS', 'false').lower() == 'true'

# Timeout Config (in minutes)
OTP_TIMEOUT_MINUTES = int(os.environ.get('OTP_TIMEOUT_MINUTES', '2'))
PASSWORD_RESET_TIMEOUT_MINUTES = int(os.environ.get('PASSWORD_RESET_TIMEOUT_MINUTES', '30'))
PAYMENT_TIMEOUT_MINUTES = int(os.environ.get('PAYMENT_TIMEOUT_MINUTES', '2'))

# Rate limiting
RATE_LIMIT_ENABLED = os.environ.get('RATE_LIMIT_ENABLED', 'true').lower() == 'true'
RATE_LIMIT_REQUESTS = int(os.environ.get('RATE_LIMIT_REQUESTS', '120'))
RATE_LIMIT_WINDOW_SECONDS = int(os.environ.get('RATE_LIMIT_WINDOW_SECONDS', '60'))

# Allowed hosts (production API domain lock)
_default_allowed_hosts = f'{SITE_DOMAIN},www.{SITE_DOMAIN},localhost,127.0.0.1'
ALLOWED_HOSTS = [
    h.strip().lower()
    for h in os.environ.get('ALLOWED_HOSTS', _default_allowed_hosts if not IS_PRODUCTION else _default_allowed_hosts).split(',')
    if h.strip()
]

# Logging / alerts
LOG_JSON = os.environ.get('LOG_JSON', 'true' if IS_PRODUCTION else 'false').lower() == 'true'
ALERT_WEBHOOK_URL = os.environ.get('ALERT_WEBHOOK_URL', '').strip() or None

# Auth lockout
LOGIN_MAX_ATTEMPTS = int(os.environ.get('LOGIN_MAX_ATTEMPTS', '5'))
LOGIN_LOCKOUT_MINUTES = int(os.environ.get('LOGIN_LOCKOUT_MINUTES', '15'))

# PayChangu Config
PAYCHANGU_SECRET_KEY = os.environ.get('PAYCHANGU_SECRET_KEY', '').strip() or None
PAYCHANGU_PUBLIC_KEY = os.environ.get('PAYCHANGU_PUBLIC_KEY', '').strip() or None
PAYCHANGU_WEBHOOK_SECRET = os.environ.get('PAYCHANGU_WEBHOOK_SECRET', '').strip() or None
PAYCHANGU_BASE_URL = os.environ.get('PAYCHANGU_BASE_URL', 'https://api.paychangu.com').rstrip('/')
PAYCHANGU_WEBHOOK_URL = f"{BACKEND_URL}/api/webhook/paychangu"

# Demo Mode — explicit only
DEMO_MODE = os.environ.get('DEMO_MODE', 'false').lower() == 'true'

# Twilio / WhatsApp Business
TWILIO_ACCOUNT_SID = os.environ.get('TWILIO_ACCOUNT_SID', '').strip() or None
TWILIO_AUTH_TOKEN = os.environ.get('TWILIO_AUTH_TOKEN', '').strip() or None
_whatsapp_number_raw = os.environ.get(
    'WHATSAPP_BUSINESS_NUMBER',
    os.environ.get('TWILIO_WHATSAPP_NUMBER', '0994123079'),
).strip()
if _whatsapp_number_raw.lower().startswith('whatsapp:'):
    _whatsapp_number_raw = _whatsapp_number_raw.split(':', 1)[1]
_whatsapp_e164 = _whatsapp_number_raw.replace(' ', '').replace('-', '')
if _whatsapp_e164 and not _whatsapp_e164.startswith('+'):
    _whatsapp_e164 = '+265' + _whatsapp_e164.lstrip('0')
TWILIO_WHATSAPP_FROM = (
    os.environ.get('TWILIO_WHATSAPP_FROM', '').strip()
    or (f'whatsapp:{_whatsapp_e164}' if _whatsapp_e164 else None)
)
WHATSAPP_BUSINESS_NUMBER = _whatsapp_e164
TWILIO_WHATSAPP_WABA_ID = os.environ.get('TWILIO_WHATSAPP_WABA_ID', '').strip() or None
TWILIO_WHATSAPP_SANDBOX = os.environ.get('TWILIO_WHATSAPP_SANDBOX', 'false').lower() == 'true'
TWILIO_WHATSAPP_SANDBOX_FROM = os.environ.get(
    'TWILIO_WHATSAPP_SANDBOX_FROM', 'whatsapp:+14155238886'
).strip()
if TWILIO_WHATSAPP_SANDBOX:
    TWILIO_WHATSAPP_FROM = TWILIO_WHATSAPP_SANDBOX_FROM

# Approved WhatsApp Content templates (ContentSid from Twilio Console)
TWILIO_WHATSAPP_TEMPLATE_TOKEN = os.environ.get('TWILIO_WHATSAPP_TEMPLATE_TOKEN', '').strip() or None
TWILIO_WHATSAPP_TEMPLATE_REMINDER = os.environ.get('TWILIO_WHATSAPP_TEMPLATE_REMINDER', '').strip() or None
TWILIO_WHATSAPP_TEMPLATE_FAILED = os.environ.get('TWILIO_WHATSAPP_TEMPLATE_FAILED', '').strip() or None

WHATSAPP_PIN_REQUIRED = os.environ.get('WHATSAPP_PIN_REQUIRED', 'true').lower() == 'true'
WHATSAPP_PIN_MAX_ATTEMPTS = int(os.environ.get('WHATSAPP_PIN_MAX_ATTEMPTS', '3'))
WHATSAPP_SERVICE_WINDOW_HOURS = int(os.environ.get('WHATSAPP_SERVICE_WINDOW_HOURS', '24'))

# Email Configuration
SMTP_HOST = os.environ.get('SMTP_HOST', 'smtp.gmail.com')
SMTP_PORT = int(os.environ.get('SMTP_PORT', '587'))
SMTP_USER = os.environ.get('SMTP_USER', '').strip()
SMTP_PASSWORD = os.environ.get('SMTP_PASSWORD', '').strip()
SENDER_EMAIL = os.environ.get('SENDER_EMAIL', BUSINESS_EMAIL).strip().lower()
SENDER_NAME = os.environ.get('SENDER_NAME', 'Utilities MW')

# MongoDB
MONGO_URL = os.environ.get('MONGO_URL', 'mongodb://localhost:27017')
DB_NAME = os.environ.get('DB_NAME', 'test_database')

# CORS — utilities.mw + www
_default_cors_prod = f'https://{SITE_DOMAIN},https://www.{SITE_DOMAIN}'
_cors_raw = os.environ.get('CORS_ORIGINS', '*' if not IS_PRODUCTION else _default_cors_prod)
CORS_ORIGINS = [o.strip() for o in _cors_raw.split(',') if o.strip()] or (['*'] if not IS_PRODUCTION else [])


def is_paychangu_configured() -> bool:
    return bool(PAYCHANGU_SECRET_KEY)


def paychangu_mode() -> str:
    if not PAYCHANGU_SECRET_KEY:
        return "unset"
    if PAYCHANGU_SECRET_KEY.startswith("sec-live-"):
        return "live"
    if PAYCHANGU_SECRET_KEY.startswith("sec-test-"):
        return "test"
    return "unknown"


def is_smtp_configured() -> bool:
    return bool(SMTP_USER and SMTP_PASSWORD)


def is_twilio_configured() -> bool:
    return bool(TWILIO_ACCOUNT_SID and TWILIO_AUTH_TOKEN)


def integration_status() -> dict:
    return {
        "paychangu": is_paychangu_configured(),
        "paychangu_mode": paychangu_mode(),
        "paychangu_public_key_set": bool(PAYCHANGU_PUBLIC_KEY),
        "paychangu_webhook_secret_set": bool(PAYCHANGU_WEBHOOK_SECRET),
        "paychangu_webhook_url": PAYCHANGU_WEBHOOK_URL,
        "smtp": is_smtp_configured(),
        "twilio": is_twilio_configured(),
        "whatsapp_number": WHATSAPP_BUSINESS_NUMBER,
        "whatsapp_sandbox": TWILIO_WHATSAPP_SANDBOX,
        "whatsapp_templates": {
            "token": bool(TWILIO_WHATSAPP_TEMPLATE_TOKEN),
            "reminder": bool(TWILIO_WHATSAPP_TEMPLATE_REMINDER),
            "failed": bool(TWILIO_WHATSAPP_TEMPLATE_FAILED),
        },
        "whatsapp_pin_required": WHATSAPP_PIN_REQUIRED,
        "whatsapp_webhook_url": f"{BACKEND_URL}/api/webhook/whatsapp/incoming",
        "demo_mode": DEMO_MODE,
        "frontend_url": FRONTEND_URL,
        "backend_url": BACKEND_URL,
        "site_domain": SITE_DOMAIN,
        "site_name": SITE_DISPLAY_NAME,
        "business_email": BUSINESS_EMAIL,
    }


def validate_production_config() -> None:
    """Fail fast on critical production misconfiguration."""
    if not IS_PRODUCTION:
        return
    errors = []
    if not JWT_SECRET or JWT_SECRET in _DEFAULT_JWT_SECRETS:
        errors.append("JWT_SECRET must be set to a strong random value in production")
    if ALLOW_DEV_OTP:
        errors.append("ALLOW_DEV_OTP must be false in production")
    if DEMO_MODE:
        errors.append("DEMO_MODE must be false in production")
    if not CORS_ORIGINS or CORS_ORIGINS == ['*']:
        errors.append("CORS_ORIGINS must list explicit origins in production (not *)")
    if REQUIRE_INTEGRATIONS:
        if not is_paychangu_configured():
            errors.append("PAYCHANGU_SECRET_KEY is required (REQUIRE_INTEGRATIONS=true)")
        if not is_smtp_configured():
            errors.append("SMTP_USER and SMTP_PASSWORD are required (REQUIRE_INTEGRATIONS=true)")
    if APP_GUARD_ENABLED and not APP_MASTER_PASSWORD_HASH:
        errors.append("APP_MASTER_PASSWORD_HASH is required when APP_GUARD_ENABLED=true")
    if not FIELD_ENCRYPTION_KEY:
        errors.append("FIELD_ENCRYPTION_KEY is required in production (run scripts/generate_security_credentials.py)")
    if not LOOKUP_PEPPER:
        errors.append("LOOKUP_PEPPER is required in production")
    if not PAYCHANGU_WEBHOOK_SECRET and is_paychangu_configured():
        errors.append("PAYCHANGU_WEBHOOK_SECRET is required in production when PayChangu is configured")
    if PASSWORD_RESET_TIMEOUT_MINUTES < 1 or PASSWORD_RESET_TIMEOUT_MINUTES > 60:
        errors.append("PASSWORD_RESET_TIMEOUT_MINUTES must be between 1 and 60")
    if errors:
        print("Production configuration errors:", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        sys.exit(1)


def log_integration_warnings(logger) -> None:
    """Warn at startup when integrations are not yet configured."""
    status = integration_status()
    if not status["paychangu"] and not DEMO_MODE:
        logger.warning(
            "PayChangu not configured — payments will fail until PAYCHANGU_SECRET_KEY is set. "
            "Use DEMO_MODE=true for staging without PayChangu."
        )
    if not status["smtp"] and not ALLOW_DEV_OTP:
        logger.warning(
            "SMTP not configured — OTP emails will not send until SMTP_USER/SMTP_PASSWORD are set. "
            "Set ALLOW_DEV_OTP=true only for local development."
        )
    if not status["twilio"]:
        logger.warning(
            "Twilio not configured — WhatsApp bot disabled until TWILIO_ACCOUNT_SID and "
            "TWILIO_AUTH_TOKEN are set."
        )
