"""
Encrypt/decrypt user PII and resolve users by identifier (supports legacy plaintext rows).
"""
from typing import Any, Dict, Optional, Tuple

from .database import db
from .field_encryption import decrypt_value, encrypt_value, lookup_hash

_SENSITIVE_USER_FIELDS = ("email", "phone", "full_name")


def prepare_user_for_storage(user: Dict[str, Any]) -> Dict[str, Any]:
    doc = dict(user)
    if doc.get("email"):
        plain_email = doc["email"]
        doc["email_lookup"] = lookup_hash(plain_email)
        doc["email"] = encrypt_value(plain_email)
    if doc.get("phone"):
        plain_phone = doc["phone"]
        doc["phone_lookup"] = lookup_hash(plain_phone)
        doc["phone"] = encrypt_value(plain_phone)
    if doc.get("full_name"):
        doc["full_name"] = encrypt_value(doc["full_name"])
    return doc


def decrypt_user_for_api(user: Optional[Dict[str, Any]]) -> Optional[Dict[str, Any]]:
    if not user:
        return user
    doc = dict(user)
    for field in _SENSITIVE_USER_FIELDS:
        if doc.get(field):
            doc[field] = decrypt_value(doc[field])
    doc.pop("email_lookup", None)
    doc.pop("phone_lookup", None)
    return doc


async def find_user_by_identifier(id_type: str, identifier: str) -> Optional[Dict[str, Any]]:
    if id_type == "email":
        hashed = lookup_hash(identifier)
        user = await db.users.find_one({"email_lookup": hashed}, {"_id": 0})
        if user:
            return user
        return await db.users.find_one({"email": identifier}, {"_id": 0})
    hashed = lookup_hash(identifier)
    user = await db.users.find_one({"phone_lookup": hashed}, {"_id": 0})
    if user:
        return user
    return await db.users.find_one({"phone": identifier}, {"_id": 0})


async def user_exists_email_or_phone(email: Optional[str], phone: Optional[str]) -> Tuple[bool, bool]:
    email_taken = False
    phone_taken = False
    if email:
        email_taken = await find_user_by_identifier("email", email) is not None
    if phone:
        phone_taken = await find_user_by_identifier("phone", phone) is not None
    return email_taken, phone_taken
