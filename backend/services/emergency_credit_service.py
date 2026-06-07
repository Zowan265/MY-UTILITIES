"""
Emergency credit (line of credit) — PayChangu main balance disbursement and auto-repay on purchase.
"""
import logging
import uuid
from datetime import datetime, timezone, timedelta
from typing import Optional

from utils.database import db
from utils.fees import calculate_platform_fee, calculate_total_with_fee
from services.paychangu_service import (
    fulfill_utility_purchase,
    check_bill_pay_funding,
)
from utils.config import DEMO_MODE

logger = logging.getLogger(__name__)

CREDIT_TERM_DAYS = 21
MAX_CREDIT = 25000
MIN_TRANSACTIONS = 3
ACTIVE_STATUSES = ("disbursed", "partially_repaid", "overdue")


def _credit_reference() -> str:
    return f"ECRED{uuid.uuid4().hex[:10].upper()}"


async def _mark_overdue_for_user(user_id: str) -> None:
    now = datetime.now(timezone.utc).isoformat()
    await db.emergency_credits.update_many(
        {
            "user_id": user_id,
            "status": {"$in": ["disbursed", "partially_repaid"]},
            "due_date": {"$lt": now},
        },
        {"$set": {"status": "overdue", "overdue_at": now}},
    )


async def get_active_credit(user_id: str) -> Optional[dict]:
    await _mark_overdue_for_user(user_id)
    return await db.emergency_credits.find_one(
        {
            "user_id": user_id,
            "status": {"$in": list(ACTIVE_STATUSES)},
        },
        {"_id": 0},
    )


async def get_outstanding_credit(user_id: str) -> dict:
    """Outstanding line-of-credit balance for checkout auto-deduction."""
    credit = await get_active_credit(user_id)
    if not credit:
        return {
            "has_outstanding": False,
            "remaining": 0,
            "credit_id": None,
        }

    remaining = round(float(credit["amount"]) - float(credit.get("amount_repaid") or 0), 2)
    if remaining <= 0:
        await db.emergency_credits.update_one(
            {"id": credit["id"]},
            {"$set": {"status": "repaid", "repaid_at": datetime.now(timezone.utc).isoformat()}},
        )
        return {"has_outstanding": False, "remaining": 0, "credit_id": None}

    due = credit.get("due_date")
    days_remaining = None
    is_overdue = credit.get("status") == "overdue"
    if due:
        try:
            due_dt = datetime.fromisoformat(due.replace("Z", "+00:00"))
            days_remaining = (due_dt - datetime.now(timezone.utc)).days
            is_overdue = days_remaining < 0 or is_overdue
        except ValueError:
            pass

    return {
        "has_outstanding": True,
        "credit_id": credit["id"],
        "amount": credit["amount"],
        "amount_repaid": credit.get("amount_repaid", 0),
        "remaining": remaining,
        "due_date": due,
        "days_remaining": days_remaining,
        "is_overdue": is_overdue,
        "status": credit.get("status"),
        "provider_code": credit.get("provider_code"),
        "disbursement_reference": credit.get("disbursement_reference"),
    }


async def compute_checkout_with_credit(user_id: str, utility_amount: float) -> dict:
    """Payment breakdown: credit repaid first, then utility (+ 4% fee on combined base)."""
    outstanding = await get_outstanding_credit(user_id)
    utility = round(float(utility_amount), 2)
    credit_repayment = round(outstanding.get("remaining") or 0, 2)
    charge_base = round(utility + credit_repayment, 2)
    fee = calculate_platform_fee(charge_base)
    total = calculate_total_with_fee(charge_base)

    return {
        "utility_amount": utility,
        "credit_repayment": credit_repayment,
        "credit_id": outstanding.get("credit_id"),
        "has_outstanding_credit": outstanding.get("has_outstanding", False),
        "credit_due_date": outstanding.get("due_date"),
        "credit_is_overdue": outstanding.get("is_overdue", False),
        "credit_days_remaining": outstanding.get("days_remaining"),
        "charge_base": charge_base,
        "fee": fee,
        "total": total,
    }


async def apply_credit_repayment(
    *,
    user_id: str,
    credit_id: str,
    amount: float,
    source_transaction_id: str,
    source_reference: str,
) -> dict:
    credit = await db.emergency_credits.find_one(
        {"id": credit_id, "user_id": user_id},
        {"_id": 0},
    )
    if not credit:
        return {"success": False, "message": "Credit not found"}

    remaining = round(float(credit["amount"]) - float(credit.get("amount_repaid") or 0), 2)
    repay_amount = round(min(float(amount), remaining), 2)
    if repay_amount <= 0:
        return {"success": True, "amount_applied": 0, "remaining": remaining}

    new_repaid = round(float(credit.get("amount_repaid") or 0) + repay_amount, 2)
    new_remaining = round(float(credit["amount"]) - new_repaid, 2)
    status = "repaid" if new_remaining <= 0 else "partially_repaid"

    repayment_record = {
        "id": str(uuid.uuid4()),
        "amount": repay_amount,
        "source_transaction_id": source_transaction_id,
        "source_reference": source_reference,
        "created_at": datetime.now(timezone.utc).isoformat(),
    }

    await db.emergency_credits.update_one(
        {"id": credit_id},
        {
            "$set": {
                "amount_repaid": new_repaid,
                "status": status,
                "last_repayment_at": datetime.now(timezone.utc).isoformat(),
                **({"repaid_at": datetime.now(timezone.utc).isoformat()} if status == "repaid" else {}),
            },
            "$push": {"repayments": repayment_record},
        },
    )

    await db.notifications.insert_one({
        "id": str(uuid.uuid4()),
        "user_id": user_id,
        "title": "Credit Repaid" if status == "repaid" else "Credit Partially Repaid",
        "message": (
            f"MWK {repay_amount:,.0f} applied to your emergency credit from payment {source_reference}."
            + ("" if status == "repaid" else f" MWK {new_remaining:,.0f} remaining.")
        ),
        "type": "emergency_credit_repayment",
        "is_read": False,
        "created_at": datetime.now(timezone.utc).isoformat(),
    })

    logger.info(
        "Credit %s repayment MWK %s via %s — status=%s remaining=%s",
        credit_id,
        repay_amount,
        source_reference,
        status,
        new_remaining,
    )

    return {
        "success": True,
        "amount_applied": repay_amount,
        "remaining": max(new_remaining, 0),
        "status": status,
    }


async def _compute_eligibility(user_id: str) -> dict:
    since = (datetime.now(timezone.utc) - timedelta(days=90)).isoformat()
    txs = await db.transactions.find(
        {"user_id": user_id, "status": "success", "created_at": {"$gte": since}},
        {"_id": 0, "amount": 1},
    ).to_list(200)

    tx_count = len(txs)
    total_spent = sum(t.get("amount", 0) for t in txs)
    active = await get_active_credit(user_id)

    eligible = tx_count >= MIN_TRANSACTIONS and not active
    max_amount = min(MAX_CREDIT, max(5000, int(total_spent * 0.15))) if eligible else 0

    return {
        "eligible": eligible,
        "max_amount": max_amount,
        "transaction_count_90d": tx_count,
        "total_spent_90d": total_spent,
        "credit_term_days": CREDIT_TERM_DAYS,
        "reason": None
        if eligible
        else (
            "Active credit outstanding — repay via your next purchase"
            if active
            else f"Need at least {MIN_TRANSACTIONS} successful payments in 90 days"
        ),
    }


async def disburse_emergency_credit(
    *,
    user_id: str,
    provider_code: str,
    account_number: str,
    amount: float,
    customer_name: Optional[str] = None,
    reason: Optional[str] = None,
) -> dict:
    """
    Disburse line of credit by paying the utility bill from PayChangu main balance (bills/pay).
    """
    if DEMO_MODE:
        return {
            "success": False,
            "message": "Emergency credit requires live PayChangu. Set DEMO_MODE=false.",
        }

    eligibility = await _compute_eligibility(user_id)
    if not eligibility["eligible"]:
        return {"success": False, "message": eligibility.get("reason", "Not eligible")}

    credit_amount = round(float(amount), 2)
    if credit_amount < 1000 or credit_amount > eligibility["max_amount"]:
        return {
            "success": False,
            "message": f"Amount must be between MWK 1,000 and MWK {eligibility['max_amount']:,}",
        }

    funding = await check_bill_pay_funding(credit_amount)
    if not funding.get("ready") and not funding.get("settling"):
        return {
            "success": False,
            "message": funding.get(
                "message",
                "Insufficient PayChangu main balance to disburse emergency credit.",
            ),
            "wallet": {
                "main_balance": funding.get("main_balance"),
                "collection_balance": funding.get("collection_balance"),
            },
        }

    reference = _credit_reference()
    fulfillment = await fulfill_utility_purchase(
        provider_code=provider_code,
        account_number=account_number,
        amount=credit_amount,
        reference=reference,
        customer_name=customer_name,
        wait_for_settlement=True,
    )

    if not fulfillment.get("success") or not fulfillment.get("token"):
        return {
            "success": False,
            "message": fulfillment.get(
                "message",
                "Could not disburse credit — PayChangu bill pay failed. Check main wallet balance.",
            ),
            "wallet": fulfillment.get("wallet"),
            "retryable": fulfillment.get("retryable", False),
        }

    due_date = (datetime.now(timezone.utc) + timedelta(days=CREDIT_TERM_DAYS)).isoformat()
    credit_id = str(uuid.uuid4())

    credit = {
        "id": credit_id,
        "user_id": user_id,
        "provider_code": provider_code,
        "account_number": account_number,
        "amount": credit_amount,
        "amount_repaid": 0,
        "reason": reason,
        "status": "disbursed",
        "disbursement_reference": reference,
        "bill_pay_reference": fulfillment.get("bill_pay_reference", reference),
        "token": fulfillment.get("token"),
        "token_units": fulfillment.get("token_units"),
        "due_date": due_date,
        "credit_term_days": CREDIT_TERM_DAYS,
        "repayments": [],
        "created_at": datetime.now(timezone.utc).isoformat(),
        "disbursed_at": datetime.now(timezone.utc).isoformat(),
    }
    await db.emergency_credits.insert_one(credit)

    await db.notifications.insert_one({
        "id": str(uuid.uuid4()),
        "user_id": user_id,
        "title": "Emergency Credit Disbursed",
        "message": (
            f"MWK {credit_amount:,.0f} paid to {provider_code} from PayChangu. "
            f"Repay within {CREDIT_TERM_DAYS} days — your next purchase will deduct the balance first."
        ),
        "type": "emergency_credit",
        "is_read": False,
        "data": {"credit_id": credit_id, "token": fulfillment.get("token")},
        "created_at": datetime.now(timezone.utc).isoformat(),
    })

    return {
        "success": True,
        "credit": {k: v for k, v in credit.items() if k != "_id"},
        "message": f"Credit disbursed via PayChangu. Repay within {CREDIT_TERM_DAYS} days.",
    }
