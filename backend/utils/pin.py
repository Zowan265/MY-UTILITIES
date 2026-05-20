"""
PIN hashing and verification (bcrypt for new hashes, SHA-256 legacy support).
"""
import hashlib
import bcrypt

_SHA256_HEX_LEN = 64


def hash_pin(pin: str) -> str:
    """Hash a numeric PIN with bcrypt."""
    return bcrypt.hashpw(pin.encode("utf-8"), bcrypt.gensalt()).decode("utf-8")


def verify_pin(pin: str, stored_hash: str) -> bool:
    """Verify PIN against bcrypt or legacy SHA-256 hex hash."""
    if not stored_hash:
        return False
    if len(stored_hash) == _SHA256_HEX_LEN and all(c in "0123456789abcdef" for c in stored_hash):
        return hashlib.sha256(pin.encode()).hexdigest() == stored_hash
    try:
        return bcrypt.checkpw(pin.encode("utf-8"), stored_hash.encode("utf-8"))
    except (ValueError, TypeError):
        return False


def needs_rehash(stored_hash: str) -> bool:
    """True if stored hash should be upgraded to bcrypt on next successful login."""
    return len(stored_hash) == _SHA256_HEX_LEN
