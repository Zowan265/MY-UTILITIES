"""
Settlement reconciliation — compare app ledger vs PayChangu verify-payment data.
PayChangu has no public bulk settlements API; use verify-payment per tx_ref + admin mark-settled.
"""
from __future__ import annotations

import logging
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any, Optional

from services.paychangu_service import get_wallet_balance, verify_payment_by_tx_ref
from utils.database import db
from utils.paychangu_webhook import extract_verify_payment_details
from utils.transaction_crypto import decrypt_transaction_for_api

logger = logging.getLogger(__name__)

SETTLEMENT_NOT_SETTLED = "not_settled"
SETTLEMENT_SETTLED = "settled"
SETTLEMENT_FAILED = "settlement_failed"

# Customer payment confirmed (eligible for bank settlement tracking)
CONFIRMED_PAYMENT_STATUSES = ("success", "processing", "fulfillment_failed")


def _confirmed_payment_query() -> dict:
    return {
        "$or": [
            {"payment_received_at": {"$exists": True, "$ne": None}},
            {"status": {"$in": list(CONFIRMED_PAYMENT_STATUSES)}},
        ]
    }


def _tx_row_for_reconciliation(tx: dict) -> dict:
    plain = decrypt_transaction_for_api(tx) or tx
    amount = float(tx.get("amount") or 0)
    fee = float(tx.get("fee") or 0)
    total = float(tx.get("total") or amount + fee)
    charges = tx.get("paychangu_charges_mwk")
    charged = tx.get("paychangu_amount_charged_mwk") or total
    platform_fee = fee
    estimated_net = total - (float(charges) if charges is not None else 0)

    return {
        "id": tx.get("id"),
        "reference": tx.get("reference"),
        "provider_code": tx.get("provider_code"),
        "account_number": plain.get("account_number"),
        "customer_name": tx.get("customer_name"),
        "status": tx.get("status"),
        "settlement_status": tx.get("settlement_status") or SETTLEMENT_NOT_SETTLED,
        "utility_amount_mwk": amount,
        "platform_fee_mwk": platform_fee,
        "total_charged_mwk": total,
        "paychangu_amount_charged_mwk": charged,
        "paychangu_charges_mwk": charges,
        "estimated_net_to_merchant_mwk": estimated_net,
        "payment_received_at": tx.get("payment_received_at"),
        "settled_at": tx.get("settled_at"),
        "settlement_note": tx.get("settlement_note"),
        "payment_channel": tx.get("paychangu_payment_channel"),
        "created_at": tx.get("created_at"),
        "completed_at": tx.get("completed_at"),
        "bill_fulfilled": tx.get("bill_fulfilled", False),
    }


async def _aggregate_settlement_summary(match_extra: Optional[dict] = None) -> dict:
    match = _confirmed_payment_query()
    if match_extra:
        match = {"$and": [match, match_extra]}

    pipeline = [
        {"$match": match},
        {
            "$group": {
                "_id": {"$ifNull": ["$settlement_status", SETTLEMENT_NOT_SETTLED]},
                "count": {"$sum": 1},
                "utility_total": {"$sum": "$amount"},
                "platform_fee_total": {"$sum": {"$ifNull": ["$fee", 0]}},
                "charged_total": {"$sum": {"$ifNull": ["$total", "$amount"]}},
                "paychangu_charges_total": {
                    "$sum": {"$ifNull": ["$paychangu_charges_mwk", 0]}
                },
            }
        },
    ]
    rows = await db.transactions.aggregate(pipeline).to_list(20)
    by_status: dict[str, dict] = {}
    for row in rows:
        key = row["_id"] or SETTLEMENT_NOT_SETTLED
        by_status[key] = {
            "count": row["count"],
            "utility_total_mwk": round(row.get("utility_total") or 0, 2),
            "platform_fee_total_mwk": round(row.get("platform_fee_total") or 0, 2),
            "charged_total_mwk": round(row.get("charged_total") or 0, 2),
            "paychangu_charges_total_mwk": round(row.get("paychangu_charges_total") or 0, 2),
        }
    for key in (SETTLEMENT_NOT_SETTLED, SETTLEMENT_SETTLED, SETTLEMENT_FAILED):
        by_status.setdefault(key, {
            "count": 0,
            "utility_total_mwk": 0,
            "platform_fee_total_mwk": 0,
            "charged_total_mwk": 0,
            "paychangu_charges_total_mwk": 0,
        })
    return by_status


async def get_settlement_reconciliation(
    *,
    settlement_status: Optional[str] = None,
    days: int = 90,
    limit: int = 200,
    skip: int = 0,
) -> dict:
    """Admin reconciliation view: ledger totals + transaction list + live wallet."""
    since = (datetime.now(timezone.utc) - timedelta(days=days)).isoformat()
    query: dict = {
        "$and": [
            _confirmed_payment_query(),
            {"created_at": {"$gte": since}},
        ]
    }
    if settlement_status and settlement_status != "all":
        if settlement_status == SETTLEMENT_NOT_SETTLED:
            query["$and"].append(
                {
                    "$or": [
                        {"settlement_status": SETTLEMENT_NOT_SETTLED},
                        {"settlement_status": {"$exists": False}},
                        {"settlement_status": None},
                    ]
                }
            )
        else:
            query["$and"].append({"settlement_status": settlement_status})

    total = await db.transactions.count_documents(query)
    txs = await db.transactions.find(query, {"_id": 0}).sort("created_at", -1).skip(skip).limit(
        min(limit, 500)
    ).to_list(min(limit, 500))

    wallet = await get_wallet_balance()
    summary = await _aggregate_settlement_summary({"created_at": {"$gte": since}})

    not_settled = summary[SETTLEMENT_NOT_SETTLED]
    settled = summary[SETTLEMENT_SETTLED]

    return {
        "success": True,
        "period_days": days,
        "summary": summary,
        "reconciliation": {
            "not_settled_count": not_settled["count"],
            "not_settled_charged_mwk": not_settled["charged_total_mwk"],
            "settled_count": settled["count"],
            "settled_charged_mwk": settled["charged_total_mwk"],
            "platform_fee_not_settled_mwk": not_settled["platform_fee_total_mwk"],
            "paychangu_charges_not_settled_mwk": not_settled["paychangu_charges_total_mwk"],
        },
        "wallet": {
            "success": wallet.get("success", False),
            "main_balance": wallet.get("main_balance"),
            "collection_balance": wallet.get("collection_balance"),
            "currency": wallet.get("currency", "MWK"),
        },
        "transactions": [_tx_row_for_reconciliation(t) for t in txs],
        "total": total,
        "skip": skip,
        "limit": limit,
        "paychangu_dashboard_url": "https://dashboard.paychangu.com",
        "notes": [
            "PayChangu does not expose a bulk settlements API — sync charges uses verify-payment per reference.",
            "Mark as settled when the payout appears in your bank/mobile statement (typically T+1/T+2).",
            "Token delivery (bills/pay) is separate from bank settlement_status.",
        ],
    }


async def sync_paychangu_charges_for_transactions(
    *,
    references: Optional[list[str]] = None,
    only_not_settled: bool = True,
    limit: int = 40,
) -> dict:
    """Pull amount/charges from PayChangu verify-payment for reconciliation."""
    query: dict = _confirmed_payment_query()
    if only_not_settled:
        query = {"$and": [query, {"settlement_status": {"$ne": SETTLEMENT_SETTLED}}]}
    if references:
        query = {"$and": [query, {"reference": {"$in": references}}]}

    txs = await db.transactions.find(query, {"_id": 0}).sort("created_at", -1).limit(
        min(limit, 100)
    ).to_list(min(limit, 100))

    updated = []
    errors = []
    for tx in txs:
        ref = tx.get("reference")
        if not ref:
            continue
        verification = await verify_payment_by_tx_ref(ref)
        if not verification.get("success"):
            errors.append({"reference": ref, "error": verification.get("message", "verify failed")})
            continue
        details = extract_verify_payment_details(verification.get("raw") or {})
        update: dict[str, Any] = {"paychangu_synced_at": datetime.now(timezone.utc).isoformat()}
        if details.get("amount_charged_mwk") is not None:
            update["paychangu_amount_charged_mwk"] = details["amount_charged_mwk"]
        if details.get("paychangu_charges_mwk") is not None:
            update["paychangu_charges_mwk"] = details["paychangu_charges_mwk"]
        if details.get("payment_channel"):
            update["paychangu_payment_channel"] = details["payment_channel"]
        if details.get("paychangu_completed_at"):
            update["paychangu_completed_at"] = details["paychangu_completed_at"]
        if details.get("status"):
            update["paychangu_status"] = details["status"]

        await db.transactions.update_one({"reference": ref}, {"$set": update})
        updated.append({"reference": ref, **{k: update[k] for k in update if k != "paychangu_synced_at"}})

    return {
        "success": True,
        "updated_count": len(updated),
        "updated": updated,
        "errors": errors,
    }


async def mark_transactions_settled(
    *,
    admin_user_id: str,
    references: Optional[list[str]] = None,
    transaction_ids: Optional[list[str]] = None,
    note: Optional[str] = None,
    settlement_date: Optional[str] = None,
    mark_failed: bool = False,
) -> dict:
    """Record bank/mobile settlement (manual reconciliation vs PayChangu dashboard)."""
    if not references and not transaction_ids:
        raise ValueError("Provide references or transaction_ids")

    query: dict = {"$or": []}
    if references:
        query["$or"].append({"reference": {"$in": references}})
    if transaction_ids:
        query["$or"].append({"id": {"$in": transaction_ids}})
    if not query["$or"]:
        raise ValueError("No identifiers provided")

    txs = await db.transactions.find(query, {"_id": 0}).to_list(500)
    if not txs:
        return {"success": False, "message": "No matching transactions", "updated_count": 0}

    new_status = SETTLEMENT_FAILED if mark_failed else SETTLEMENT_SETTLED
    settled_at = settlement_date or datetime.now(timezone.utc).isoformat()
    total_charged = sum(float(t.get("total") or t.get("amount") or 0) for t in txs)

    for tx in txs:
        await db.transactions.update_one(
            {"id": tx["id"]},
            {
                "$set": {
                    "settlement_status": new_status,
                    "settled_at": settled_at,
                    "settled_by": admin_user_id,
                    "settlement_note": (note or "").strip() or None,
                }
            },
        )

    record = {
        "id": str(uuid.uuid4()),
        "references": [t.get("reference") for t in txs if t.get("reference")],
        "transaction_ids": [t["id"] for t in txs],
        "settlement_status": new_status,
        "marked_by": admin_user_id,
        "marked_at": datetime.now(timezone.utc).isoformat(),
        "settlement_date": settled_at,
        "note": note,
        "total_charged_mwk": round(total_charged, 2),
        "count": len(txs),
    }
    await db.settlement_records.insert_one(record)

    return {
        "success": True,
        "updated_count": len(txs),
        "settlement_status": new_status,
        "settlement_record_id": record["id"],
        "references": record["references"],
    }


async def persist_paychangu_payment_details(reference: str, verify_body: dict) -> None:
    """Store PayChangu charges/amount from verify response after payment confirmed."""
    details = extract_verify_payment_details(verify_body)
    if not details:
        return
    update: dict[str, Any] = {}
    if details.get("amount_charged_mwk") is not None:
        update["paychangu_amount_charged_mwk"] = details["amount_charged_mwk"]
    if details.get("paychangu_charges_mwk") is not None:
        update["paychangu_charges_mwk"] = details["paychangu_charges_mwk"]
    if details.get("payment_channel"):
        update["paychangu_payment_channel"] = details["payment_channel"]
    if details.get("paychangu_completed_at"):
        update["paychangu_completed_at"] = details["paychangu_completed_at"]
    if update:
        update["paychangu_synced_at"] = datetime.now(timezone.utc).isoformat()
        await db.transactions.update_one({"reference": reference}, {"$set": update})
