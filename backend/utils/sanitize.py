"""
Input sanitization helpers for API request fields.
"""
import html
import re
from typing import Optional

# Strip control chars except common whitespace
_CONTROL_CHARS = re.compile(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]")
# Safe display names: letters, numbers, spaces, common punctuation
_NAME_PATTERN = re.compile(r"^[\w\s\-'.]{1,100}$", re.UNICODE)
_PHONE_PATTERN = re.compile(r"^\+?[0-9]{9,15}$")
_PIN_PATTERN = re.compile(r"^[0-9]{4,6}$")
_OTP_PATTERN = re.compile(r"^[0-9]{6}$")
_REFERENCE_PATTERN = re.compile(r"^[A-Za-z0-9_\-]{1,128}$")


def strip_control_chars(value: str) -> str:
    return _CONTROL_CHARS.sub("", value or "")


def sanitize_text(value: Optional[str], *, max_length: int = 500) -> str:
    """Trim, strip control chars, and HTML-escape plain text fields."""
    if value is None:
        return ""
    cleaned = strip_control_chars(str(value)).strip()
    if len(cleaned) > max_length:
        cleaned = cleaned[:max_length]
    return html.escape(cleaned, quote=False)


def sanitize_name(value: Optional[str]) -> str:
    cleaned = strip_control_chars(str(value or "")).strip()
    if len(cleaned) < 2:
        raise ValueError("Name must be at least 2 characters")
    if len(cleaned) > 100:
        raise ValueError("Name must be 100 characters or fewer")
    if not _NAME_PATTERN.match(cleaned):
        raise ValueError("Name contains invalid characters")
    return cleaned


def sanitize_email(value: Optional[str]) -> str:
    cleaned = strip_control_chars(str(value or "")).strip().lower()
    if not cleaned or "@" not in cleaned or len(cleaned) > 254:
        raise ValueError("Invalid email address")
    local, _, domain = cleaned.partition("@")
    if not local or not domain or ".." in cleaned:
        raise ValueError("Invalid email address")
    return cleaned


def sanitize_phone(value: Optional[str]) -> str:
    cleaned = strip_control_chars(str(value or "")).replace(" ", "").replace("-", "")
    if not cleaned.startswith("+"):
        cleaned = "+265" + cleaned.lstrip("0")
    if not _PHONE_PATTERN.match(cleaned):
        raise ValueError("Invalid phone number")
    return cleaned


def sanitize_pin(value: Optional[str]) -> str:
    cleaned = strip_control_chars(str(value or "")).strip()
    if not _PIN_PATTERN.match(cleaned):
        raise ValueError("PIN must be 4-6 digits")
    return cleaned


def sanitize_otp(value: Optional[str]) -> str:
    cleaned = strip_control_chars(str(value or "")).strip()
    if not _OTP_PATTERN.match(cleaned):
        raise ValueError("Verification code must be 6 digits")
    return cleaned


def sanitize_identifier(value: Optional[str]) -> str:
    cleaned = strip_control_chars(str(value or "")).strip()
    if not cleaned or len(cleaned) > 254:
        raise ValueError("Identifier is required")
    if "@" in cleaned:
        return sanitize_email(cleaned)
    return sanitize_phone(cleaned)


def sanitize_reference(value: Optional[str]) -> str:
    cleaned = strip_control_chars(str(value or "")).strip()
    if not _REFERENCE_PATTERN.match(cleaned):
        raise ValueError("Invalid reference")
    return cleaned
