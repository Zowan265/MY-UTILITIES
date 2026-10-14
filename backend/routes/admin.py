"""
Admin Routes
"""
import logging
from datetime import datetime, timezone, timedelta
from typing import Any, Optional

from fastapi import APIRouter, HTTPException, Depends
from pydantic import BaseModel, Field

from services.paychangu_service import (
    bill_pay_reference,
    check_bill_pay_funding,
    get_bill_transaction_details,
    get_wallet_balance,
    settle_collection_to_main_balance,
)
from services.settlement_service import (
    SETTLEMENT_FAILED,
    get_settlement_reconciliation,
    mark_transactions_settled,
    sync_paychangu_charges_for_transactions,
)
from utils.database import db
from utils.auth import get_admin_user
from utils.transaction_crypto import decrypt_transaction_for_api
from utils.fees import PLATFORM_FEE_PERCENT
from services.refund_service import refund_failed_fulfillment
from routes.auth import normalize_identifier
from utils.field_encryption import lookup_hash
from utils.user_crypto import decrypt_user_for_api

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/admin", tags=["Admin"])

STUCK_PAYMENT_STATUSES = ("processing", "fulfillment_failed", "paid_settling")
_USER_SENSITIVE_FIELDS = ("pin_hash", "phone_lookup", "email_lookup", "otp_code", "otp_hash")


def _sanitize_user_for_admin(user: dict) -> dict:
    plain = decrypt_user_for_api(user) or {}
    for field in _USER_SENSITIVE_FIELDS:
        plain.pop(field, None)
    return plain


class MarkSettledRequest(BaseModel):
    references: list[str] = Field(default_factory=list)
    transaction_ids: list[str] = Field(default_factory=list)
    note: Optional[str] = None
    settlement_date: Optional[str] = None
    mark_failed: bool = False


class SyncChargesRequest(BaseModel):
    references: list[str] = Field(default_factory=list)
    only_not_settled: bool = True
    limit: int = 40


class CloseRefundedRequest(BaseModel):
    note: Optional[str] = None


@router.get("/analytics")
async def get_admin_analytics(admin_user: dict = Depends(get_admin_user)):
    """Get admin analytics dashboard data"""
    
    total_users = await db.users.count_documents({})
    admin_users = await db.users.count_documents({"is_admin": True})
    
    thirty_days_ago = (datetime.now(timezone.utc) - timedelta(days=30)).isoformat()
    new_users_30d = await db.users.count_documents({"created_at": {"$gte": thirty_days_ago}})
    
    total_transactions = await db.transactions.count_documents({})
    successful_transactions = await db.transactions.count_documents({"status": "success"})
    pending_transactions = await db.transactions.count_documents({"status": "pending"})
    failed_transactions = await db.transactions.count_documents({"status": "failed"})
    stuck_payments = await db.transactions.count_documents(
        {"status": {"$in": list(STUCK_PAYMENT_STATUSES)}}
    )
    not_settled_bank = await db.transactions.count_documents(
        {
            "payment_received_at": {"$exists": True, "$ne": None},
            "$or": [
                {"settlement_status": "not_settled"},
                {"settlement_status": {"$exists": False}},
                {"settlement_status": None},
            ],
        }
    )
    
    revenue_pipeline = [
        {"$match": {"status": "success"}},
        {"$group": {"_id": None, "total": {"$sum": "$amount"}}}
    ]
    revenue_result = await db.transactions.aggregate(revenue_pipeline).to_list(1)
    total_revenue = revenue_result[0]["total"] if revenue_result else 0
    
    service_pipeline = [
        {"$match": {"status": "success"}},
        {"$group": {
            "_id": "$provider_code",
            "count": {"$sum": 1},
            "revenue": {"$sum": "$amount"}
        }},
        {"$sort": {"count": -1}}
    ]
    service_stats = await db.transactions.aggregate(service_pipeline).to_list(100)
    
    recent_transactions = await db.transactions.find(
        {}, {"_id": 0}
    ).sort("created_at", -1).limit(10).to_list(10)
    
    recent_users_raw = await db.users.find(
        {}, {"_id": 0}
    ).sort("created_at", -1).limit(10).to_list(10)
    recent_users = [_sanitize_user_for_admin(u) for u in recent_users_raw]
    
    daily_stats = []
    for i in range(7):
        day_start = datetime.now(timezone.utc).replace(hour=0, minute=0, second=0, microsecond=0) - timedelta(days=i)
        day_end = day_start + timedelta(days=1)
        
        day_pipeline = [
            {"$match": {
                "created_at": {"$gte": day_start.isoformat(), "$lt": day_end.isoformat()},
                "status": "success"
            }},
            {"$group": {"_id": None, "count": {"$sum": 1}, "revenue": {"$sum": "$amount"}}}
        ]
        day_result = await db.transactions.aggregate(day_pipeline).to_list(1)
        
        daily_stats.append({
            "date": day_start.strftime("%Y-%m-%d"),
            "day": day_start.strftime("%a"),
            "transactions": day_result[0]["count"] if day_result else 0,
            "revenue": day_result[0]["revenue"] if day_result else 0
        })
    
    daily_stats.reverse()
    
    return {
        "users": {
            "total": total_users,
            "admins": admin_users,
            "new_last_30_days": new_users_30d
        },
        "transactions": {
            "total": total_transactions,
            "successful": successful_transactions,
            "pending": pending_transactions,
            "failed": failed_transactions,
            "stuck_payments": stuck_payments,
            "not_settled_bank": not_settled_bank,
        },
        "revenue": {
            "total": total_revenue,
            "currency": "MWK"
        },
        "service_breakdown": service_stats,
        "daily_stats": daily_stats,
        "recent_transactions": recent_transactions,
        "recent_users": recent_users
    }


@router.get("/earnings")
async def get_company_earnings(
    days: int = 90,
    limit: int = 100,
    skip: int = 0,
    status: Optional[str] = None,
    admin_user: dict = Depends(get_admin_user),
):
    """
    Company earnings from platform fees across all transactions.
    Accessible to admins who have unlocked the admin area.
    """
    since = (datetime.now(timezone.utc) - timedelta(days=max(1, min(days, 365)))).isoformat()
    match: dict[str, Any] = {"created_at": {"$gte": since}}
    if status:
        match["status"] = status

    fee_pipeline = [
        {"$match": match},
        {
            "$group": {
                "_id": None,
                "transaction_count": {"$sum": 1},
                "utility_volume_mwk": {"$sum": "$amount"},
                "platform_fees_mwk": {"$sum": {"$ifNull": ["$fee", 0]}},
                "total_charged_mwk": {"$sum": {"$ifNull": ["$total", "$amount"]}},
            }
        },
    ]
    totals_row = await db.transactions.aggregate(fee_pipeline).to_list(1)
    totals = totals_row[0] if totals_row else {}

    success_match = {**match, "status": "success"}
    success_pipeline = [
        {"$match": success_match},
        {
            "$group": {
                "_id": None,
                "count": {"$sum": 1},
                "utility_volume_mwk": {"$sum": "$amount"},
                "platform_fees_mwk": {"$sum": {"$ifNull": ["$fee", 0]}},
                "total_charged_mwk": {"$sum": {"$ifNull": ["$total", "$amount"]}},
            }
        },
    ]
    success_row = await db.transactions.aggregate(success_pipeline).to_list(1)
    success_totals = success_row[0] if success_row else {}

    provider_pipeline = [
        {"$match": success_match},
        {
            "$group": {
                "_id": "$provider_code",
                "count": {"$sum": 1},
                "utility_volume_mwk": {"$sum": "$amount"},
                "platform_fees_mwk": {"$sum": {"$ifNull": ["$fee", 0]}},
                "total_charged_mwk": {"$sum": {"$ifNull": ["$total", "$amount"]}},
            }
        },
        {"$sort": {"platform_fees_mwk": -1}},
    ]
    by_provider = await db.transactions.aggregate(provider_pipeline).to_list(100)

    daily_fee_stats = []
    for i in range(min(days, 30)):
        day_start = datetime.now(timezone.utc).replace(
            hour=0, minute=0, second=0, microsecond=0
        ) - timedelta(days=i)
        day_end = day_start + timedelta(days=1)
        day_match = {
            "status": "success",
            "created_at": {"$gte": day_start.isoformat(), "$lt": day_end.isoformat()},
        }
        day_pipeline = [
            {"$match": day_match},
            {
                "$group": {
                    "_id": None,
                    "count": {"$sum": 1},
                    "platform_fees_mwk": {"$sum": {"$ifNull": ["$fee", 0]}},
                    "utility_volume_mwk": {"$sum": "$amount"},
                }
            },
        ]
        day_result = await db.transactions.aggregate(day_pipeline).to_list(1)
        daily_fee_stats.append(
            {
                "date": day_start.strftime("%Y-%m-%d"),
                "day": day_start.strftime("%a"),
                "transactions": day_result[0]["count"] if day_result else 0,
                "platform_fees_mwk": round(
                    day_result[0].get("platform_fees_mwk") or 0, 2
                )
                if day_result
                else 0,
                "utility_volume_mwk": round(
                    day_result[0].get("utility_volume_mwk") or 0, 2
                )
                if day_result
                else 0,
            }
        )
    daily_fee_stats.reverse()

    query = dict(match)
    total_count = await db.transactions.count_documents(query)
    rows = await db.transactions.find(query, {"_id": 0}).sort(
        "created_at", -1
    ).skip(skip).limit(min(limit, 200)).to_list(min(limit, 200))

    transactions = []
    for tx in rows:
        plain = decrypt_transaction_for_api(tx) or tx
        amount = float(tx.get("amount") or 0)
        fee = float(tx.get("fee") or 0)
        total = float(tx.get("total") or amount + fee)
        transactions.append(
            {
                "id": tx.get("id"),
                "reference": tx.get("reference"),
                "user_id": tx.get("user_id"),
                "provider_code": tx.get("provider_code"),
                "account_number": plain.get("account_number"),
                "customer_name": tx.get("customer_name"),
                "status": tx.get("status"),
                "utility_amount_mwk": amount,
                "platform_fee_mwk": fee,
                "platform_fee_percent": PLATFORM_FEE_PERCENT,
                "total_charged_mwk": total,
                "payment_method": tx.get("payment_method"),
                "refund_amount": tx.get("refund_amount"),
                "refund_status": tx.get("refund_status"),
                "created_at": tx.get("created_at"),
                "completed_at": tx.get("completed_at"),
                "payment_received_at": tx.get("payment_received_at"),
            }
        )

    return {
        "success": True,
        "period_days": days,
        "platform_fee_percent": PLATFORM_FEE_PERCENT,
        "summary": {
            "all_transactions": {
                "count": totals.get("transaction_count", 0),
                "utility_volume_mwk": round(totals.get("utility_volume_mwk") or 0, 2),
                "platform_fees_mwk": round(totals.get("platform_fees_mwk") or 0, 2),
                "total_charged_mwk": round(totals.get("total_charged_mwk") or 0, 2),
            },
            "successful_only": {
                "count": success_totals.get("count", 0),
                "utility_volume_mwk": round(
                    success_totals.get("utility_volume_mwk") or 0, 2
                ),
                "platform_fees_mwk": round(
                    success_totals.get("platform_fees_mwk") or 0, 2
                ),
                "total_charged_mwk": round(
                    success_totals.get("total_charged_mwk") or 0, 2
                ),
            },
        },
        "by_provider": [
            {
                "provider_code": row["_id"],
                "count": row["count"],
                "utility_volume_mwk": round(row.get("utility_volume_mwk") or 0, 2),
                "platform_fees_mwk": round(row.get("platform_fees_mwk") or 0, 2),
                "total_charged_mwk": round(row.get("total_charged_mwk") or 0, 2),
            }
            for row in by_provider
        ],
        "daily_fees": daily_fee_stats,
        "transactions": transactions,
        "pagination": {
            "total": total_count,
            "skip": skip,
            "limit": min(limit, 200),
        },
    }


@router.get("/users")
async def get_all_users(
    skip: int = 0,
    limit: int = 50,
    search: Optional[str] = None,
    admin_user: dict = Depends(get_admin_user)
):
    """Get all users (admin only). `search` matches an exact phone or email
    (e.g. 0994123079 or name@example.com) via the lookup hash."""
    limit = min(limit, 200)
    query: dict = {}
    if search:
        _, normalized = normalize_identifier(search.strip())
        search_hash = lookup_hash(normalized)
        query = {"$or": [{"phone_lookup": search_hash}, {"email_lookup": search_hash}]}

    users_raw = await db.users.find(query, {"_id": 0}).skip(skip).limit(limit).sort("created_at", -1).to_list(limit)
    users = [_sanitize_user_for_admin(u) for u in users_raw]
    total = await db.users.count_documents(query)
    return {"users": users, "total": total, "skip": skip, "limit": limit}


@router.get("/transactions")
async def get_all_transactions(
    skip: int = 0,
    limit: int = 50,
    status: Optional[str] = None,
    provider: Optional[str] = None,
    search: Optional[str] = None,
    admin_user: dict = Depends(get_admin_user)
):
    """Get all transactions with customer details (admin only). Search by reference, phone, or email."""
    limit = min(limit, 200)
    query: dict[str, Any] = {}
    if status:
        query["status"] = status
    if provider:
        query["provider_code"] = provider

    search_term = (search or "").strip()
    if search_term:
        or_clauses: list[dict[str, Any]] = [{"reference": search_term}]
        _, normalized = normalize_identifier(search_term)
        search_hash = lookup_hash(normalized)
        matching_users = await db.users.find(
            {
                "$or": [
                    {"phone_lookup": search_hash},
                    {"email_lookup": search_hash},
                    {"id": search_term},
                ]
            },
            {"_id": 0, "id": 1},
        ).to_list(20)
        user_ids = [u["id"] for u in matching_users if u.get("id")]
        if user_ids:
            or_clauses.append({"user_id": {"$in": user_ids}})
        query["$or"] = or_clauses

    transactions = await db.transactions.find(query, {"_id": 0}).skip(skip).limit(limit).sort("created_at", -1).to_list(limit)
    total = await db.transactions.count_documents(query)

    user_ids = list({tx["user_id"] for tx in transactions if tx.get("user_id")})
    users_map: dict[str, dict] = {}
    if user_ids:
        users_raw = await db.users.find({"id": {"$in": user_ids}}, {"_id": 0}).to_list(len(user_ids))
        for user in users_raw:
            users_map[user["id"]] = _sanitize_user_for_admin(user)

    enriched = []
    for tx in transactions:
        plain = decrypt_transaction_for_api(tx) or tx
        user = users_map.get(tx.get("user_id"), {})
        enriched.append(
            {
                **plain,
                "user": {
                    "id": user.get("id") or tx.get("user_id"),
                    "full_name": user.get("full_name"),
                    "phone": user.get("phone"),
                    "email": user.get("email"),
                },
            }
        )

    return {"transactions": enriched, "total": total, "skip": skip, "limit": limit}


def _wallet_settlement_hints(main: float, collection: float) -> list[str]:
    hints: list[str] = []
    if main < 0:
        hints.append(
            f"Main balance is negative (MWK {main:,.0f}). Bill pay API uses main_balance only."
        )
    elif collection > 0 and main < collection:
        hints.append(
            f"MWK {collection:,.0f} in collection_balance from checkout — may block immediate bills/pay."
        )
    hints.append(
        "Bank settlement: automatic T+1/T+2 to your linked account after merchant KYC (PayChangu dashboard → Payouts & Settlements)."
    )
    hints.append(
        "Token delivery: separate from bank settlement — requires main_balance for POST /bills/pay."
    )
    return hints


def _stuck_tx_flags(utility_amount_mwk: float, main: float, collection: float) -> dict[str, Any]:
    amount = float(utility_amount_mwk)
    return {
        "utility_amount_mwk": amount,
        "main_sufficient": main >= amount,
        "collection_covers_utility": collection >= amount,
        "likely_settlement_block": main < amount and collection >= amount,
        "total_wallet_mwk": main + collection,
    }


@router.get("/stuck-payments")
async def get_stuck_payments(
    limit: int = 100,
    admin_user: dict = Depends(get_admin_user),
):
    """
    Paid checkout transactions waiting on PayChangu bill pay (token not issued).
    Includes wallet collection vs main balance for settlement debugging.
    """
    wallet = await get_wallet_balance()
    main = wallet.get("main_balance", 0) if wallet.get("success") else None
    collection = wallet.get("collection_balance", 0) if wallet.get("success") else None

    stuck = await db.transactions.find(
        {"status": {"$in": list(STUCK_PAYMENT_STATUSES)}},
        {"_id": 0},
    ).sort("created_at", -1).limit(min(limit, 200)).to_list(min(limit, 200))

    funding_sample = await check_bill_pay_funding(1.0) if wallet.get("success") else {}

    items = []
    for tx in stuck:
        plain = decrypt_transaction_for_api(tx) or tx
        amount = float(tx.get("amount") or 0)
        flags = (
            _stuck_tx_flags(amount, main, collection)
            if main is not None and collection is not None
            else {}
        )
        items.append(
            {
                "id": tx.get("id"),
                "reference": tx.get("reference"),
                "user_id": tx.get("user_id"),
                "provider_code": tx.get("provider_code"),
                "account_number": plain.get("account_number"),
                "customer_name": tx.get("customer_name"),
                "amount": amount,
                "fee": tx.get("fee"),
                "total": tx.get("total"),
                "status": tx.get("status"),
                "settlement_status": tx.get("settlement_status", "not_settled"),
                "payment_method": tx.get("payment_method"),
                "fulfillment_error": tx.get("fulfillment_error"),
                "payment_settling": tx.get("payment_settling"),
                "payment_received_at": tx.get("payment_received_at"),
                "paychangu_status": tx.get("paychangu_status"),
                "created_at": tx.get("created_at"),
                "bill_fulfilled": tx.get("bill_fulfilled", False),
                "settlement": flags,
            }
        )

    return {
        "success": True,
        "count": len(items),
        "wallet": {
            "success": wallet.get("success", False),
            "currency": wallet.get("currency", "MWK"),
            "main_balance": main,
            "collection_balance": collection,
            "environment": wallet.get("environment"),
            "negative_main": (main or 0) < 0,
            "settlement_hints": _wallet_settlement_hints(main or 0, collection or 0),
            "bill_pay_ready_sample": funding_sample.get("ready"),
            "message": funding_sample.get("message") if not funding_sample.get("ready") else None,
        },
        "transactions": items,
        "paychangu_dashboard_url": "https://dashboard.paychangu.com",
    }


@router.post("/stuck-payments/{transaction_id}/retry-fulfillment")
async def admin_retry_stuck_fulfillment(
    transaction_id: str,
    admin_user: dict = Depends(get_admin_user),
):
    """Retry PayChangu bills/pay for a stuck (processing / fulfillment_failed) transaction."""
    from routes.transactions import _run_bill_fulfillment, save_meter_number, create_notification

    tx = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")

    if tx.get("bill_fulfilled"):
        return {
            "success": True,
            "message": "Token already issued" if tx.get("token") else "Payment already fulfilled",
            "transaction": decrypt_transaction_for_api(tx),
        }

    if tx.get("status") not in STUCK_PAYMENT_STATUSES and tx.get("status") != "success":
        raise HTTPException(
            status_code=400,
            detail=f"Transaction status '{tx.get('status')}' is not eligible for fulfillment retry",
        )

    reference = tx.get("reference")
    fulfillment = await _run_bill_fulfillment(tx)

    if fulfillment.get("success"):
        token = fulfillment.get("token")
        provider = await db.providers.find_one({"code": tx["provider_code"]}, {"_id": 0})
        success_update = {
            "status": "success",
            "token": token,
            "token_units": fulfillment.get("token_units"),
            "bill_fulfilled": True,
            "fulfillment_error": None,
            "payment_settling": False,
            "completed_at": datetime.now(timezone.utc).isoformat(),
        }
        if provider and provider.get("type") == "tv":
            success_update["expires_at"] = (
                datetime.now(timezone.utc) + timedelta(days=30)
            ).isoformat()

        await db.transactions.update_one({"reference": reference}, {"$set": success_update})
        await save_meter_number(tx["user_id"], tx, provider)
        await create_notification(
            user_id=tx["user_id"],
            title="Token Ready" if token else "Payment Confirmed",
            message=f"Your {tx['provider_code']} token is ready." if token else f"Your {tx['provider_code']} payment has been confirmed.",
            notification_type="payment_success",
            data={"transaction_id": tx["id"], "provider_code": tx["provider_code"], "token": token},
        )
        updated = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
        logger.info("Admin retried fulfillment OK for %s", reference)
        return {
            "success": True,
            "message": "Utility token issued via PayChangu" if token else "Payment confirmed via PayChangu",
            "token": token,
            "transaction": decrypt_transaction_for_api(updated),
        }

    err = fulfillment.get("message", "Fulfillment failed")
    new_status = "processing" if fulfillment.get("settling") else "fulfillment_failed"
    await db.transactions.update_one(
        {"reference": reference},
        {
            "$set": {
                "status": new_status,
                "fulfillment_error": err,
                "payment_settling": fulfillment.get("settling", False),
            }
        },
    )
    raise HTTPException(
        status_code=502,
        detail={
            "message": err,
            "settling": fulfillment.get("settling", False),
            "wallet": fulfillment.get("wallet"),
        },
    )


async def _apply_token_delivery_to_transaction(
    tx: dict,
    *,
    token: str,
    token_units: float | None,
    admin_user: dict,
) -> dict:
    """Mark transaction successful and notify customer when token is available."""
    from routes.transactions import create_notification, save_meter_number

    reference = tx.get("reference")
    provider = await db.providers.find_one({"code": tx["provider_code"]}, {"_id": 0})
    success_update = {
        "status": "success",
        "token": token,
        "token_units": token_units,
        "bill_fulfilled": True,
        "fulfillment_error": None,
        "payment_settling": False,
        "completed_at": datetime.now(timezone.utc).isoformat(),
    }
    if provider and provider.get("type") == "tv":
        success_update["expires_at"] = (
            datetime.now(timezone.utc) + timedelta(days=30)
        ).isoformat()

    await db.transactions.update_one({"reference": reference}, {"$set": success_update})
    await save_meter_number(tx["user_id"], tx, provider)
    await create_notification(
        user_id=tx["user_id"],
        title="Token Ready",
        message=f"Your {tx['provider_code']} token is ready.",
        notification_type="payment_success",
        data={
            "transaction_id": tx["id"],
            "provider_code": tx["provider_code"],
            "token": token,
        },
    )
    updated = await db.transactions.find_one({"id": tx["id"]}, {"_id": 0})
    logger.info("Token delivered to user for %s (admin %s)", reference, admin_user.get("id"))
    return decrypt_transaction_for_api(updated)


@router.post("/stuck-payments/{transaction_id}/sync-token")
async def admin_sync_token_from_paychangu(
    transaction_id: str,
    admin_user: dict = Depends(get_admin_user),
):
    """
    Pull ESCOM/utility token from PayChangu (GET /bills/getTransactions) when bill pay
    succeeded in PayChangu but the app did not store the token.
    """
    tx = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")

    if tx.get("bill_fulfilled"):
        return {
            "success": True,
            "message": "Token already on file" if tx.get("token") else "Payment already fulfilled (no token expected for this biller)",
            "transaction": decrypt_transaction_for_api(tx),
        }

    checkout_ref = (tx.get("reference") or "").strip()
    lookup_refs = []
    if checkout_ref:
        lookup_refs.append(bill_pay_reference(checkout_ref))
        lookup_refs.append(checkout_ref)

    recovered = None
    used_ref = None
    for ref in lookup_refs:
        result = await get_bill_transaction_details(ref)
        if result.get("token"):
            recovered = result
            used_ref = ref
            break

    if not recovered:
        raise HTTPException(
            status_code=404,
            detail={
                "message": (
                    "No token found in PayChangu for this payment. "
                    "Confirm the bill shows success in the PayChangu dashboard."
                ),
                "references_checked": lookup_refs,
            },
        )

    plain = await _apply_token_delivery_to_transaction(
        tx,
        token=recovered["token"],
        token_units=recovered.get("token_units"),
        admin_user=admin_user,
    )
    return {
        "success": True,
        "message": f"Token synced from PayChangu ({used_ref})",
        "token": recovered["token"],
        "transaction": plain,
    }


@router.post("/stuck-payments/{transaction_id}/close-refunded")
async def admin_close_stuck_as_refunded(
    transaction_id: str,
    body: CloseRefundedRequest = CloseRefundedRequest(),
    admin_user: dict = Depends(get_admin_user),
):
    """
    Refund a stuck paid transaction to the customer's original payment method (no token issued).
    """
    tx = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")

    if tx.get("bill_fulfilled"):
        raise HTTPException(
            status_code=400,
            detail="Payment already fulfilled — cannot close as refunded",
        )

    if tx.get("status") not in STUCK_PAYMENT_STATUSES and tx.get("status") != "refunded":
        raise HTTPException(
            status_code=400,
            detail=f"Transaction status '{tx.get('status')}' is not a stuck payment",
        )

    customer = await db.users.find_one({"id": tx.get("user_id")}, {"_id": 0}) or {}

    note = (body.note or "").strip() or "Refunded by admin — no token issued"
    result = await refund_failed_fulfillment(
        tx,
        source="admin_close",
        admin_user_id=admin_user.get("id"),
        note=note,
        user=customer,
    )
    if not result.get("success") and not result.get("already_refunded"):
        raise HTTPException(status_code=400, detail=result.get("message", "Refund failed"))

    reference = tx.get("reference")
    close_update: dict[str, Any] = {
        "settlement_status": SETTLEMENT_FAILED,
        "settlement_note": note,
        "paychangu_status": "refunded",
    }
    if result.get("already_refunded"):
        close_update["status"] = "refunded"
    await db.transactions.update_one(
        {"id": transaction_id},
        {"$set": close_update},
    )

    updated = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
    logger.info("Admin closed stuck payment as refunded: %s (%s)", reference, transaction_id)
    return {
        "success": True,
        "message": result.get("message") or "Transaction refunded to customer's original payment method",
        "refund_amount": result.get("refund_amount"),
        "transaction": decrypt_transaction_for_api(updated),
    }


@router.get("/settlements/reconciliation")
async def settlements_reconciliation(
    settlement_status: Optional[str] = None,
    days: int = 90,
    limit: int = 200,
    skip: int = 0,
    admin_user: dict = Depends(get_admin_user),
):
    """Compare confirmed payments vs bank settlement status (PayChangu verify + ledger)."""
    return await get_settlement_reconciliation(
        settlement_status=settlement_status,
        days=days,
        limit=limit,
        skip=skip,
    )


@router.post("/settlements/sync-charges")
async def settlements_sync_charges(
    body: SyncChargesRequest,
    admin_user: dict = Depends(get_admin_user),
):
    """Pull PayChangu charges/amount from verify-payment for reconciliation rows."""
    return await sync_paychangu_charges_for_transactions(
        references=body.references or None,
        only_not_settled=body.only_not_settled,
        limit=body.limit,
    )


@router.post("/settlements/mark-settled")
async def settlements_mark_settled(
    body: MarkSettledRequest,
    admin_user: dict = Depends(get_admin_user),
):
    """Mark transactions as settled to bank (after matching PayChangu dashboard / bank statement)."""
    if not body.references and not body.transaction_ids:
        raise HTTPException(status_code=400, detail="Provide references or transaction_ids")
    try:
        return await mark_transactions_settled(
            admin_user_id=admin_user["id"],
            references=body.references or None,
            transaction_ids=body.transaction_ids or None,
            note=body.note,
            settlement_date=body.settlement_date,
            mark_failed=body.mark_failed,
        )
    except ValueError as e:
        raise HTTPException(status_code=400, detail=str(e))


@router.get("/settlements/history")
async def settlements_history(
    limit: int = 50,
    admin_user: dict = Depends(get_admin_user),
):
    """Audit log of admin settlement mark actions."""
    records = await db.settlement_records.find({}, {"_id": 0}).sort("marked_at", -1).limit(
        min(limit, 200)
    ).to_list(min(limit, 200))
    return {"success": True, "records": records, "count": len(records)}


@router.post("/paychangu/settle-collection")
async def admin_settle_paychangu_collection(
    admin_user: dict = Depends(get_admin_user),
):
    """
    Move PayChangu collection_balance → main_balance when checkout funds are stuck
    in collection (required for bills/pay and wallet-backed utility payments).
    """
    result = await settle_collection_to_main_balance()
    # PayChangu has no public collection→main API. Return a structured 200 so the
    # admin UI can show dashboard instructions instead of a generic 502 error.
    if result.get("manual_required") or (
        not result.get("success") and not result.get("skipped") and not result.get("settled")
    ):
        return {
            "success": False,
            "settled": False,
            "manual_required": True,
            "message": result.get("message")
            or (
                "PayChangu does not expose an API to move collection → main. "
                "Open the PayChangu dashboard → Wallet and transfer collection "
                "balance to main balance, then retry stuck payments."
            ),
            "main_balance": result.get("main_balance") or result.get("main_balance_after"),
            "collection_balance": result.get("collection_balance")
            or result.get("collection_balance_after"),
            "dashboard_url": result.get("dashboard_url") or "https://dashboard.paychangu.com",
            "attempted": result.get("attempted"),
        }
    logger.info(
        "Admin PayChangu collection settle by %s: settled=%s collection=%s→%s main=%s→%s",
        admin_user.get("id"),
        result.get("settled"),
        result.get("collection_balance_before"),
        result.get("collection_balance_after", result.get("collection_balance")),
        result.get("main_balance_before"),
        result.get("main_balance_after", result.get("main_balance")),
    )
    return {"success": True, **result}


@router.put("/users/{user_id}/toggle-admin")
async def toggle_user_admin(
    user_id: str,
    admin_user: dict = Depends(get_admin_user)
):
    """Toggle admin status for a user"""
    user = await db.users.find_one({"id": user_id}, {"_id": 0})
    if not user:
        raise HTTPException(status_code=404, detail="User not found")
    
    new_admin_status = not user.get("is_admin", False)
    await db.users.update_one({"id": user_id}, {"$set": {"is_admin": new_admin_status}})
    
    return {"success": True, "user_id": user_id, "is_admin": new_admin_status}


async def _complete_transaction_record(tx: dict) -> dict:
    """
    Verify payment with PayChangu and run real bill fulfillment for a pending
    transaction. Never fabricates a token — if PayChangu hasn't confirmed the
    payment yet, or bill pay doesn't succeed, this raises instead of forcing
    the transaction to "success" with a made-up value.
    """
    if tx.get("status") not in ("pending", "processing"):
        raise HTTPException(
            status_code=400,
            detail=f"Transaction is already {tx.get('status')}",
        )

    from routes.transactions import _verify_paychangu_payment, _apply_payment_status_update

    verification = await _verify_paychangu_payment(tx)
    if not verification.get("success"):
        raise HTTPException(
            status_code=409,
            detail=verification.get("message") or "PayChangu has not confirmed this payment yet",
        )

    new_status = await _apply_payment_status_update(tx, verification.get("paychangu_status", "pending"))
    updated = await db.transactions.find_one({"id": tx["id"]}, {"_id": 0})

    if new_status != "success":
        raise HTTPException(
            status_code=502,
            detail=(updated or {}).get("fulfillment_error") or "PayChangu bill fulfillment did not succeed",
        )

    return updated or {**tx, "status": new_status}


@router.post("/transactions/{transaction_id}/complete")
async def complete_transaction(
    transaction_id: str,
    admin_user: dict = Depends(get_admin_user),
):
    """Complete a single pending transaction (admin only)."""
    tx = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")

    updated = await _complete_transaction_record(tx)
    return {
        "success": True,
        "transaction_id": transaction_id,
        "token": updated.get("token"),
        "status": updated.get("status"),
    }


@router.post("/transactions/complete-all-pending")
async def complete_all_pending_transactions(
    admin_user: dict = Depends(get_admin_user),
):
    """Complete all pending transactions (admin only)."""
    pending = await db.transactions.find(
        {"status": "pending"}, {"_id": 0}
    ).to_list(500)

    completed = []
    errors = []
    for tx in pending:
        try:
            updated = await _complete_transaction_record(tx)
            completed.append(
                {
                    "transaction_id": tx["id"],
                    "reference": tx.get("reference"),
                    "token": updated.get("token"),
                }
            )
        except HTTPException as exc:
            errors.append(
                {"transaction_id": tx["id"], "error": exc.detail}
            )

    return {
        "success": True,
        "completed": completed,
        "completed_count": len(completed),
        "errors": errors,
    }


class LoadSheddingScheduleIn(BaseModel):
    area: str
    windows: list[dict] = Field(default_factory=list)
    active: bool = True


@router.get("/load-shedding")
async def list_load_shedding_schedules(admin_user: dict = Depends(get_admin_user)):
    """List admin-maintained outage schedules (area + local time windows)."""
    rows = await db.load_shedding_schedules.find({}, {"_id": 0}).sort("area", 1).to_list(200)
    return {"schedules": rows}


@router.put("/load-shedding")
async def upsert_load_shedding_schedule(
    payload: LoadSheddingScheduleIn,
    admin_user: dict = Depends(get_admin_user),
):
    """Create or replace the outage windows for one supply area."""
    from services.meter_engine import clean_area, normalize_load_shedding_windows

    try:
        area = clean_area(payload.area)
        windows = normalize_load_shedding_windows(payload.windows)
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    if not area:
        raise HTTPException(status_code=422, detail="area is required")
    now = datetime.now(timezone.utc).isoformat()
    stored = {
        "id": area,
        "area": area,
        "windows": windows,
        "active": payload.active,
        "updated_at": now,
    }
    await db.load_shedding_schedules.update_one({"area": area}, {"$set": stored}, upsert=True)
    return {"success": True, "schedule": stored}


@router.delete("/load-shedding/{area}")
async def delete_load_shedding_schedule(area: str, admin_user: dict = Depends(get_admin_user)):
    """Remove one area's outage schedule. Meters in that area then use the flat rate."""
    result = await db.load_shedding_schedules.delete_one({"area": area})
    deleted = result["deleted_count"] if isinstance(result, dict) else result.deleted_count
    if deleted == 0:
        raise HTTPException(status_code=404, detail="Schedule not found")
    return {"success": True, "area": area}
