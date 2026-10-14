"""
Delete a user account and associated personal data (store compliance).
Transaction records are anonymized for audit/legal retention.
"""
import logging
from datetime import datetime, timezone

from utils.database import db

logger = logging.getLogger(__name__)

_DELETED_USER_PREFIX = "deleted_"


async def get_wallet_balance(user_id: str) -> float:
    wallet = await db.wallets.find_one({"user_id": user_id}, {"_id": 0, "balance": 1})
    if not wallet:
        return 0.0
    return float(wallet.get("balance") or 0)


async def delete_user_account(user_id: str) -> None:
    """Remove personal data for *user_id*; anonymize financial audit rows."""
    uid = user_id
    now = datetime.now(timezone.utc).isoformat()
    anon = f"{_DELETED_USER_PREFIX}{uid}"

    # Personal / preference data — delete outright.
    personal_collections = [
        ("saved_accounts", {"user_id": uid}),
        ("notifications", {"user_id": uid}),
        ("notification_settings", {"user_id": uid}),
        ("security_settings", {"user_id": uid}),
        ("user_security_settings", {"user_id": uid}),
        ("qr_codes", {"user_id": uid}),
        ("budgets", {"user_id": uid}),
        ("auto_pay_rules", {"user_id": uid}),
        ("trusted_beneficiaries", {"user_id": uid}),
        ("fraud_alerts", {"user_id": uid}),
        ("security_events", {"user_id": uid}),
        ("user_devices", {"user_id": uid}),
        ("wallet_topups", {"user_id": uid}),
        ("wallets", {"user_id": uid}),
        ("user_achievements", {"user_id": uid}),
        ("points_history", {"user_id": uid}),
        ("referrals", {"referrer_id": uid}),
        ("referrals", {"referred_id": uid}),
        ("pin_verifications", {"user_id": uid}),
        ("two_factor_codes", {"user_id": uid}),
        ("meter_readings", {"user_id": uid}),
        ("scheduled_payments", {"user_id": uid}),
        ("reminders", {"user_id": uid}),
        ("due_dates", {"user_id": uid}),
        ("whatsapp_sessions", {"user_id": uid}),
    ]
    for collection, query in personal_collections:
        try:
            result = await getattr(db, collection).delete_many(query)
            if result.deleted_count:
                logger.info("Deleted %s rows from %s for user %s", result.deleted_count, collection, uid)
        except AttributeError:
            pass

    # OTP / pending registration tied to user identifiers — best-effort cleanup.
    user = await db.users.find_one({"id": uid}, {"_id": 0})
    if user:
        from utils.user_crypto import decrypt_user_for_api

        plain = decrypt_user_for_api(user) or {}
        for field in ("email", "phone"):
            value = plain.get(field)
            if value:
                await db.otp_codes.delete_many({"identifier": value})

    # Split groups: remove member entries (keep group if others remain).
    async for group in db.split_groups.find({"members.user_id": uid}, {"_id": 0, "id": 1, "members": 1}):
        members = [m for m in group.get("members", []) if m.get("user_id") != uid]
        if members:
            await db.split_groups.update_one({"id": group["id"]}, {"$set": {"members": members}})
        else:
            await db.split_groups.delete_one({"id": group["id"]})
            await db.split_bills.delete_many({"group_id": group["id"]})

    # Anonymize transactions (retain amounts for compliance, strip PII).
    await db.transactions.update_many(
        {"user_id": uid},
        {
            "$set": {
                "user_id": anon,
                "account_number": "[deleted]",
                "customer_name": "[deleted]",
                "deleted_at": now,
            }
        },
    )

    await db.users.delete_one({"id": uid})
    logger.info("Account deleted and data anonymized for user %s", uid)
