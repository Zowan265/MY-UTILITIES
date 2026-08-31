"""
Configuration settings for the API
"""
import os
import secrets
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
    'BUSINESS_EMAIL', 'support@utilities.mw'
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
_jwt_secret_env = os.environ.get('JWT_SECRET', '').strip()
if _jwt_secret_env and _jwt_secret_env not in _DEFAULT_JWT_SECRETS:
    JWT_SECRET = _jwt_secret_env
elif IS_PRODUCTION:
    # Leave the (missing/weak) value in place so validate_production_config()
    # fails fast at startup instead of silently using a public constant.
    JWT_SECRET = _jwt_secret_env or 'change-me-before-production'
else:
    # Dev: never fall back to the public constant baked into the repo.
    # Use an ephemeral per-process secret so forged tokens are impossible.
    JWT_SECRET = secrets.token_hex(32)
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
# OTP_TIMEOUT_MINUTES is the single global OTP timer — every OTP/2FA code across
# the platform must use it (auth, PIN reset, 2FA enrollment, clients via
# expires_in_seconds in API responses).
OTP_TIMEOUT_MINUTES = int(os.environ.get('OTP_TIMEOUT_MINUTES', '10'))
# Full payment window: our platform → PayChangu checkout → return.
PAYMENT_TIMEOUT_MINUTES = max(int(os.environ.get('PAYMENT_TIMEOUT_MINUTES', '10')), 10)
# Inactivity auto-logout — enforced server-side and exposed to clients via /api/limits.
SESSION_INACTIVITY_TIMEOUT_MINUTES = max(
    int(os.environ.get('SESSION_INACTIVITY_TIMEOUT_MINUTES', '20')),
    1,
)

# PayChangu Config
PAYCHANGU_SECRET_KEY = os.environ.get('PAYCHANGU_SECRET_KEY', '').strip() or None
PAYCHANGU_PUBLIC_KEY = os.environ.get('PAYCHANGU_PUBLIC_KEY', '').strip() or None
PAYCHANGU_WEBHOOK_SECRET = os.environ.get('PAYCHANGU_WEBHOOK_SECRET', '').strip() or None
PAYCHANGU_BASE_URL = os.environ.get('PAYCHANGU_BASE_URL', 'https://api.paychangu.com').rstrip('/')
PAYCHANGU_WEBHOOK_URL = f"{BACKEND_URL}/api/webhook/paychangu"
# When checkout lands in collection_balance, try to move funds to main_balance for bills/pay.
PAYCHANGU_AUTO_SETTLE_COLLECTION = os.environ.get(
    'PAYCHANGU_AUTO_SETTLE_COLLECTION', 'true'
).lower() == 'true'
PAYCHANGU_SETTLE_COLLECTION_PATH = (
    os.environ.get('PAYCHANGU_SETTLE_COLLECTION_PATH', '').strip() or None
)

# Demo Mode — explicit only
DEMO_MODE = os.environ.get('DEMO_MODE', 'false').lower() == 'true'

# Meter OCR (optional Gemini Vision). Accept either env name.
GOOGLE_API_KEY = (
    os.environ.get('GOOGLE_API_KEY', '').strip()
    or os.environ.get('GEMINI_API_KEY', '').strip()
    or None
)

# OAuth (Google) — optional social sign-in
_DEFAULT_GOOGLE_CLIENT_ID = '85258223530-o1ckmnks10uguqkjp5kbv92o5e33bpuu.apps.googleusercontent.com'
GOOGLE_CLIENT_ID = os.environ.get('GOOGLE_CLIENT_ID', '').strip() or None
if IS_PRODUCTION and SITE_DOMAIN == 'utilities.mw' and not GOOGLE_CLIENT_ID:
    GOOGLE_CLIENT_ID = _DEFAULT_GOOGLE_CLIENT_ID

# Web Push (VAPID) — generate with: npx web-push generate-vapid-keys
VAPID_PUBLIC_KEY = os.environ.get('VAPID_PUBLIC_KEY', '').strip() or None
VAPID_PRIVATE_KEY = os.environ.get('VAPID_PRIVATE_KEY', '').strip() or None
VAPID_CONTACT_EMAIL = os.environ.get('VAPID_CONTACT_EMAIL', BUSINESS_EMAIL).strip().lower()

# WhatsApp Cloud API (Meta) — bill-pay chatbot
WHATSAPP_VERIFY_TOKEN = os.environ.get('WHATSAPP_VERIFY_TOKEN', '').strip() or None
WHATSAPP_APP_SECRET = os.environ.get('WHATSAPP_APP_SECRET', '').strip() or None
WHATSAPP_ACCESS_TOKEN = os.environ.get('WHATSAPP_ACCESS_TOKEN', '').strip() or None
WHATSAPP_PHONE_NUMBER_ID = os.environ.get('WHATSAPP_PHONE_NUMBER_ID', '').strip() or None
WHATSAPP_GRAPH_VERSION = os.environ.get('WHATSAPP_GRAPH_VERSION', 'v21.0').strip() or 'v21.0'

# Email Configuration (SendGrid API preferred; SMTP fallback)
SENDGRID_API_KEY = os.environ.get('SENDGRID_API_KEY', '').strip() or None
SMTP_HOST = os.environ.get('SMTP_HOST', 'smtp.gmail.com')
SMTP_PORT = int(os.environ.get('SMTP_PORT', '587'))
SMTP_USER = os.environ.get('SMTP_USER', '').strip()
SMTP_PASSWORD = os.environ.get('SMTP_PASSWORD', '').strip()
SENDER_EMAIL = os.environ.get('SENDER_EMAIL', 'noreply@utilities.mw').strip().lower()
SENDER_NAME = os.environ.get('SENDER_NAME', 'utilities.mw')

# Admin security alerts — a real-time email fires when someone fails to log
# in or fails to register, so it can be seen as a phone notification via the
# Mail/Gmail app. `support@utilities.mw` now forwards to this same Gmail
# inbox via Cloudflare Email Routing, so this defaults directly to Gmail to
# skip the extra forwarding hop. Override with ADMIN_ALERT_EMAIL to point
# alerts elsewhere.
ADMIN_ALERT_EMAIL = os.environ.get('ADMIN_ALERT_EMAIL', 'info.utilities.mw@gmail.com').strip().lower()
ADMIN_SECURITY_ALERTS_ENABLED = os.environ.get('ADMIN_SECURITY_ALERTS_ENABLED', 'true').lower() == 'true'

# MongoDB
MONGO_URL = os.environ.get('MONGO_URL', 'mongodb://localhost:27017')
DB_NAME = os.environ.get('DB_NAME', 'test_database')

# Supabase (Postgres) backend
# Use Supabase "Connection string" (Database Settings → Connection string).
# Example format: postgresql://postgres:<password>@<host>:5432/postgres?sslmode=require
SUPABASE_DB_CONNECTION_STRING = os.environ.get('SUPABASE_DB_CONNECTION_STRING', '').strip() or None

# Choose database backend. If empty, we auto-detect:
# - supabase when SUPABASE_DB_CONNECTION_STRING is set
# - otherwise mongo
DB_BACKEND = os.environ.get('DB_BACKEND', '').strip().lower()
if not DB_BACKEND:
    DB_BACKEND = 'supabase' if SUPABASE_DB_CONNECTION_STRING else 'mongodb'

# CORS — utilities.mw + www
_default_cors_prod = f'https://{SITE_DOMAIN},https://www.{SITE_DOMAIN}'
_cors_raw = os.environ.get('CORS_ORIGINS', '*' if not IS_PRODUCTION else _default_cors_prod)
CORS_ORIGINS = [o.strip() for o in _cors_raw.split(',') if o.strip()] or (['*'] if not IS_PRODUCTION else [])


def is_paychangu_configured() -> bool:
    return bool(PAYCHANGU_SECRET_KEY)


def is_whatsapp_configured() -> bool:
    """Ready to send and receive WhatsApp Cloud API messages."""
    return bool(WHATSAPP_ACCESS_TOKEN and WHATSAPP_PHONE_NUMBER_ID)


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


def is_sendgrid_configured() -> bool:
    return bool(SENDGRID_API_KEY)


def is_email_configured() -> bool:
    return is_sendgrid_configured() or is_smtp_configured()


def integration_status() -> dict:
    return {
        "paychangu": is_paychangu_configured(),
        "paychangu_mode": paychangu_mode(),
        "paychangu_public_key_set": bool(PAYCHANGU_PUBLIC_KEY),
        "paychangu_webhook_secret_set": bool(PAYCHANGU_WEBHOOK_SECRET),
        "paychangu_webhook_url": PAYCHANGU_WEBHOOK_URL,
        "sendgrid": is_sendgrid_configured(),
        "smtp": is_smtp_configured(),
        "email": is_email_configured(),
        "demo_mode": DEMO_MODE,
        "frontend_url": FRONTEND_URL,
        "backend_url": BACKEND_URL,
        "site_domain": SITE_DOMAIN,
        "site_name": SITE_DISPLAY_NAME,
        "business_email": BUSINESS_EMAIL,
        "google_oauth": bool(GOOGLE_CLIENT_ID),
        "whatsapp": is_whatsapp_configured(),
        "whatsapp_phone_number_id_set": bool(WHATSAPP_PHONE_NUMBER_ID),
        "whatsapp_verify_token_set": bool(WHATSAPP_VERIFY_TOKEN),
        "whatsapp_app_secret_set": bool(WHATSAPP_APP_SECRET),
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
        if not is_email_configured():
            errors.append(
                "SENDGRID_API_KEY or SMTP_USER/SMTP_PASSWORD is required (REQUIRE_INTEGRATIONS=true)"
            )
    if DB_BACKEND == 'supabase':
        if not SUPABASE_DB_CONNECTION_STRING:
            errors.append("SUPABASE_DB_CONNECTION_STRING is required when DB_BACKEND=supabase")
    if APP_GUARD_ENABLED and not APP_MASTER_PASSWORD_HASH:
        errors.append("APP_MASTER_PASSWORD_HASH is required when APP_GUARD_ENABLED=true")
    if not FIELD_ENCRYPTION_KEY:
        errors.append("FIELD_ENCRYPTION_KEY is required in production (run scripts/generate_security_credentials.py)")
    if not LOOKUP_PEPPER:
        errors.append("LOOKUP_PEPPER is required in production")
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
    if not status["email"] and not ALLOW_DEV_OTP:
        logger.warning(
            "Email not configured — OTP emails will not send until SENDGRID_API_KEY or "
            "SMTP_USER/SMTP_PASSWORD are set. Set ALLOW_DEV_OTP=true only for local development."
        )
    if not GOOGLE_API_KEY and not DEMO_MODE:
        logger.warning(
            "GOOGLE_API_KEY not set — meter photo OCR will fall back to client text / manual entry. "
            "Create a Gemini key at https://aistudio.google.com/apikey for server-side vision."
        )
    if not is_whatsapp_configured():
        logger.warning(
            "WhatsApp Cloud API not configured — bill-pay chatbot is idle until "
            "WHATSAPP_ACCESS_TOKEN, WHATSAPP_PHONE_NUMBER_ID, WHATSAPP_VERIFY_TOKEN, "
            "and WHATSAPP_APP_SECRET are set. See docs/WHATSAPP_BOT_SETUP.md."
        )
