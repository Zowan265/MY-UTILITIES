"""
MongoDB index definitions for high-traffic queries.
"""
import logging

logger = logging.getLogger(__name__)

INDEX_SPECS = [
    ("users", [("id", 1)], {"unique": True}),
    ("users", [("email_lookup", 1)], {"sparse": True}),
    ("users", [("phone_lookup", 1)], {"sparse": True}),
    ("users", [("created_at", -1)], {}),
    ("transactions", [("id", 1)], {"unique": True}),
    ("transactions", [("user_id", 1), ("created_at", -1)], {}),
    ("transactions", [("reference", 1)], {"unique": True, "sparse": True}),
    ("transactions", [("status", 1), ("created_at", -1)], {}),
    ("otp_codes", [("identifier", 1)], {"unique": True}),
    ("otp_codes", [("purpose", 1), ("expires_at", 1)], {}),
    ("notifications", [("user_id", 1), ("created_at", -1)], {}),
    ("security_events", [("user_id", 1), ("created_at", -1)], {}),
    ("webhook_logs", [("reference", 1)], {}),
    ("webhook_logs", [("created_at", -1)], {}),
    ("whatsapp_sessions", [("phone", 1)], {"unique": True}),
    ("transactions", [("whatsapp_phone", 1), ("channel", 1), ("created_at", -1)], {"sparse": True}),
    ("transactions", [("channel", 1), ("status", 1), ("whatsapp_reminder_sent", 1)], {"sparse": True}),
    ("meters", [("user_id", 1)], {}),
    ("meters", [("meter_number", 1)], {}),
    ("beneficiaries", [("user_id", 1)], {}),
    ("wallet_transactions", [("user_id", 1), ("created_at", -1)], {}),
    ("login_attempts", [("identifier", 1)], {"unique": True}),
    ("audit_logs", [("created_at", -1)], {}),
]


async def ensure_indexes(db) -> None:
    created = 0
    for collection_name, keys, options in INDEX_SPECS:
        collection = db[collection_name]
        name = await collection.create_index(keys, **options)
        logger.info("Index ensured: %s.%s", collection_name, name)
        created += 1
    logger.info("Ensured %s MongoDB indexes", created)
