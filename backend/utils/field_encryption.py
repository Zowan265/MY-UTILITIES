"""
AES-256-GCM encryption for sensitive fields at rest (PII, account numbers).
Legacy plaintext values are returned unchanged until migrated on next write.
"""
import base64
import hashlib
import os
from typing import Optional

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

from .config import FIELD_ENCRYPTION_KEY, IS_PRODUCTION, LOOKUP_PEPPER

ENC_PREFIX = "enc:v1:"
_NONCE_LEN = 12


def encryption_enabled() -> bool:
    return bool(FIELD_ENCRYPTION_KEY)


def _encryption_key() -> bytes:
    if not FIELD_ENCRYPTION_KEY:
        if IS_PRODUCTION:
            raise RuntimeError(
                "FIELD_ENCRYPTION_KEY is not set. Run: python scripts/generate_security_credentials.py"
            )
        raise RuntimeError("FIELD_ENCRYPTION_KEY is not set")
    try:
        key = base64.urlsafe_b64decode(FIELD_ENCRYPTION_KEY.encode())
    except Exception as exc:
        raise RuntimeError("FIELD_ENCRYPTION_KEY must be base64url-encoded 32 bytes") from exc
    if len(key) != 32:
        raise RuntimeError("FIELD_ENCRYPTION_KEY must decode to exactly 32 bytes")
    return key


def is_encrypted(value: Optional[str]) -> bool:
    return bool(value and isinstance(value, str) and value.startswith(ENC_PREFIX))


def encrypt_value(plaintext: Optional[str]) -> Optional[str]:
    if plaintext is None or plaintext == "":
        return plaintext
    if not encryption_enabled():
        return plaintext
    if is_encrypted(plaintext):
        return plaintext
    key = _encryption_key()
    nonce = os.urandom(_NONCE_LEN)
    ciphertext = AESGCM(key).encrypt(nonce, plaintext.encode("utf-8"), None)
    blob = base64.urlsafe_b64encode(nonce + ciphertext).decode("ascii")
    return f"{ENC_PREFIX}{blob}"


def decrypt_value(value: Optional[str]) -> Optional[str]:
    if value is None or value == "":
        return value
    if not is_encrypted(value):
        return value
    if not encryption_enabled():
        return value
    key = _encryption_key()
    raw = base64.urlsafe_b64decode(value[len(ENC_PREFIX) :].encode())
    nonce, ciphertext = raw[:_NONCE_LEN], raw[_NONCE_LEN:]
    return AESGCM(key).decrypt(nonce, ciphertext, None).decode("utf-8")


def lookup_hash(normalized_value: str) -> str:
    """Deterministic hash for email/phone lookups without storing plaintext."""
    pepper = LOOKUP_PEPPER or ""
    payload = f"{pepper}:{normalized_value}".encode("utf-8")
    return hashlib.sha256(payload).hexdigest()
