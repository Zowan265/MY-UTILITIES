"""
Encrypt/decrypt sensitive transaction fields at rest.
"""
from typing import Any, Dict, List, Optional

from .field_encryption import decrypt_value, encrypt_value

_TRANSACTION_SENSITIVE = ("account_number", "token", "utility_token")


def prepare_transaction_for_storage(tx: Dict[str, Any]) -> Dict[str, Any]:
    doc = dict(tx)
    for field in _TRANSACTION_SENSITIVE:
        if doc.get(field):
            doc[field] = encrypt_value(str(doc[field]))
    return doc


def decrypt_transaction_for_api(tx: Optional[Dict[str, Any]]) -> Optional[Dict[str, Any]]:
    if not tx:
        return tx
    doc = dict(tx)
    for field in _TRANSACTION_SENSITIVE:
        if doc.get(field):
            doc[field] = decrypt_value(str(doc[field]))
    return doc


def decrypt_transactions_list(transactions: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    return [decrypt_transaction_for_api(t) for t in transactions]
