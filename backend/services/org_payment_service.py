"""Organization bulk payment helpers (PayChangu, wallet, cheque)."""
import logging
import uuid
from datetime import datetime, timezone, timedelta
from typing import Any, Dict, List, Optional

from fastapi import HTTPException

from models.schemas import ChequePaymentRequest
from services.paychangu_service import fulfill_utility_purchase
from utils.config import PAYMENT_TIMEOUT_MINUTES
from utils.database import db
from utils.fees import calculate_platform_fee, calculate_total_with_fee
from utils.meter_monitoring import on_utility_payment_success
from utils.transaction_crypto import prepare_transaction_for_storage, decrypt_transaction_for_api

logger = logging.getLogger(__name__)

ORG_PAYMENT_METHODS = {"paychangu", "wallet", "cheque"}


async def _get_approved_org(org_id: str) -> dict:
    org = await db.organizations.find_one({"id": org_id}, {"_id": 0})
    if not org:
        raise HTTPException(status_code=404, detail="Organization not found")
    if org["status"] != "approved":
        raise HTTPException(
            status_code=400,
            detail="Organization must be approved before making payments",
        )
    return org


def _normalize_meters(meters: List[dict]) -> List[dict]:
    if not meters:
        raise HTTPException(status_code=400, detail="At least one meter is required")
    normalized = []
    for meter in meters:
        amount = float(meter.get("amount") or 0)
        if amount <= 0:
            raise HTTPException(
                status_code=400,
                detail=f"Invalid amount for meter {meter.get('meter_number', '?')}",
            )
        normalized.append(
            {
                "meter_number": str(meter["meter_number"]).strip(),
                "provider_code": str(meter["provider_code"]).strip(),
                "amount": amount,
            }
        )
    return normalized


async def _validate_org_meters(org_id: str, meters: List[dict]) -> None:
    registered = await db.organization_meters.find(
        {"organization_id": org_id, "is_active": True},
        {"_id": 0, "meter_number": 1},
    ).to_list(500)
    registered_numbers = {m["meter_number"] for m in registered}
    for meter in meters:
        if meter["meter_number"] not in registered_numbers:
            raise HTTPException(
                status_code=400,
                detail=f"Meter {meter['meter_number']} is not registered for this organization",
            )


def _calculate_bulk_totals(meters: List[dict]) -> dict:
    subtotal = round(sum(m["amount"] for m in meters), 2)
    fee = calculate_platform_fee(subtotal)
    total = calculate_total_with_fee(subtotal)
    return {"subtotal": subtotal, "fee": fee, "total": total}


async def create_cheque_payment(
    org_id: str,
    meters: List[dict],
    user_id: str,
    *,
    cheque_number: Optional[str] = None,
    cheque_date: Optional[str] = None,
    bank_name: Optional[str] = None,
    notes: Optional[str] = None,
) -> dict:
    org = await _get_approved_org(org_id)
    meters = _normalize_meters(meters)
    await _validate_org_meters(org_id, meters)
    totals = _calculate_bulk_totals(meters)

    cheque_request = ChequePaymentRequest(
        organization_id=org_id,
        meters=meters,
        total_amount=totals["subtotal"],
        cheque_number=cheque_number,
        cheque_date=cheque_date,
        bank_name=bank_name,
        notes=notes,
        submitted_by=user_id,
    )
    await db.cheque_requests.insert_one(cheque_request.model_dump())
    return {
        "success": True,
        "payment_method": "cheque",
        "cheque_request": cheque_request.model_dump(),
        "organization_name": org["name"],
    }


async def create_paychangu_bulk_payment(
    org_id: str,
    meters: List[dict],
    user_id: str,
) -> dict:
    org = await _get_approved_org(org_id)
    meters = _normalize_meters(meters)
    await _validate_org_meters(org_id, meters)
    totals = _calculate_bulk_totals(meters)

    batch_id = str(uuid.uuid4())
    tx_id = str(uuid.uuid4())
    reference = f"ORG{datetime.now(timezone.utc).strftime('%Y%m%d%H%M%S')}{tx_id[:8].upper()}"
    payment_expires_at = (
        datetime.now(timezone.utc) + timedelta(minutes=PAYMENT_TIMEOUT_MINUTES)
    ).isoformat()

    batch = {
        "id": batch_id,
        "organization_id": org_id,
        "meters": meters,
        "subtotal": totals["subtotal"],
        "fee": totals["fee"],
        "total": totals["total"],
        "payment_method": "paychangu",
        "status": "pending",
        "submitted_by": user_id,
        "parent_transaction_id": tx_id,
        "created_at": datetime.now(timezone.utc).isoformat(),
    }
    await db.org_bulk_payments.insert_one(batch)

    first_meter = meters[0]
    parent_tx = {
        "id": tx_id,
        "user_id": user_id,
        "organization_id": org_id,
        "bulk_payment_id": batch_id,
        "is_org_bulk": True,
        "bulk_meters": meters,
        "provider_code": first_meter["provider_code"],
        "account_number": f"{org['name']} ({len(meters)} meters)",
        "amount": totals["subtotal"],
        "fee": totals["fee"],
        "total": totals["total"],
        "charge_base": totals["subtotal"],
        "currency": "MWK",
        "status": "pending",
        "settlement_status": "not_settled",
        "reference": reference,
        "payment_method": "paychangu",
        "payment_expires_at": payment_expires_at,
        "created_at": datetime.now(timezone.utc).isoformat(),
    }
    stored = prepare_transaction_for_storage(parent_tx)
    await db.transactions.insert_one(stored)

    response_tx = decrypt_transaction_for_api(stored)
    return {
        "success": True,
        "payment_method": "paychangu",
        "bulk_payment_id": batch_id,
        "transaction": response_tx,
        "payment_timeout_seconds": PAYMENT_TIMEOUT_MINUTES * 60,
        "organization_name": org["name"],
        "meter_count": len(meters),
        **totals,
    }


async def create_wallet_bulk_payment(
    org_id: str,
    meters: List[dict],
    user_id: str,
    *,
    customer_name: Optional[str] = None,
) -> dict:
    from routes.wallet import add_wallet_transaction, get_or_create_wallet

    org = await _get_approved_org(org_id)
    meters = _normalize_meters(meters)
    await _validate_org_meters(org_id, meters)
    totals = _calculate_bulk_totals(meters)

    wallet = await get_or_create_wallet(user_id)
    if wallet["balance"] < totals["total"]:
        raise HTTPException(
            status_code=400,
            detail=(
                f"Insufficient wallet balance. Need MWK {totals['total']:,.0f} "
                f"(includes platform fee), have MWK {wallet['balance']:,.0f}"
            ),
        )

    tokens = []
    child_transactions = []
    batch_id = str(uuid.uuid4())
    batch_reference = f"OW{datetime.now(timezone.utc).strftime('%Y%m%d%H%M%S')}{batch_id[:8].upper()}"

    for meter in meters:
        tx_id = str(uuid.uuid4())
        reference = f"{batch_reference}-{len(tokens) + 1}"
        fulfillment = await fulfill_utility_purchase(
            provider_code=meter["provider_code"],
            account_number=meter["meter_number"],
            amount=float(meter["amount"]),
            reference=reference,
            customer_name=customer_name,
            wait_for_settlement=True,
        )
        if not fulfillment.get("success") or not fulfillment.get("token"):
            raise HTTPException(
                status_code=502,
                detail={
                    "message": fulfillment.get(
                        "message",
                        "Could not issue utility token from PayChangu",
                    ),
                    "meter_number": meter["meter_number"],
                    "provider_code": meter["provider_code"],
                    "completed_meters": tokens,
                },
            )

        token = fulfillment["token"]
        token_units = fulfillment.get("token_units")
        tokens.append(
            {
                "meter_number": meter["meter_number"],
                "provider_code": meter["provider_code"],
                "amount": meter["amount"],
                "token": token,
                "units": token_units,
            }
        )

        fee = calculate_platform_fee(meter["amount"])
        tx = {
            "id": tx_id,
            "user_id": user_id,
            "organization_id": org_id,
            "bulk_payment_id": batch_id,
            "provider_code": meter["provider_code"],
            "account_number": meter["meter_number"],
            "amount": meter["amount"],
            "fee": fee,
            "total": calculate_total_with_fee(meter["amount"]),
            "status": "success",
            "token": token,
            "token_units": token_units,
            "bill_fulfilled": True,
            "reference": reference,
            "payment_method": "wallet",
            "currency": "MWK",
            "created_at": datetime.now(timezone.utc).isoformat(),
            "completed_at": datetime.now(timezone.utc).isoformat(),
        }
        stored = prepare_transaction_for_storage(tx)
        await db.transactions.insert_one(stored)
        child_transactions.append(decrypt_transaction_for_api(stored))
        await on_utility_payment_success(tx, token_units=token_units)

    new_balance = wallet["balance"] - totals["total"]
    await db.wallets.update_one(
        {"user_id": user_id},
        {
            "$set": {
                "balance": new_balance,
                "updated_at": datetime.now(timezone.utc).isoformat(),
            }
        },
    )
    await add_wallet_transaction(
        user_id,
        "debit",
        totals["total"],
        f"Corporate bulk payment — {org['name']} ({len(meters)} meters)",
        batch_reference,
        totals["fee"],
    )

    await db.org_bulk_payments.insert_one(
        {
            "id": batch_id,
            "organization_id": org_id,
            "meters": meters,
            "subtotal": totals["subtotal"],
            "fee": totals["fee"],
            "total": totals["total"],
            "payment_method": "wallet",
            "status": "completed",
            "submitted_by": user_id,
            "tokens": tokens,
            "reference": batch_reference,
            "processed_at": datetime.now(timezone.utc).isoformat(),
            "created_at": datetime.now(timezone.utc).isoformat(),
        }
    )

    await db.notifications.insert_one(
        {
            "id": str(uuid.uuid4()),
            "user_id": user_id,
            "title": "Corporate Payment Complete",
            "message": (
                f"Paid MWK {totals['subtotal']:,.0f} for {len(meters)} meters "
                f"at {org['name']} from your wallet."
            ),
            "type": "payment_success",
            "data": {"bulk_payment_id": batch_id, "tokens": tokens},
            "read": False,
            "created_at": datetime.now(timezone.utc).isoformat(),
        }
    )

    return {
        "success": True,
        "payment_method": "wallet",
        "bulk_payment_id": batch_id,
        "tokens": tokens,
        "transactions": child_transactions,
        "new_wallet_balance": new_balance,
        "organization_name": org["name"],
        **totals,
    }


async def fulfill_organization_bulk_payment(
    parent_tx: dict,
    *,
    wait_for_settlement: bool = True,
) -> dict:
    """Fulfill all meters on a paid corporate PayChangu bulk checkout."""
    if parent_tx.get("bill_fulfilled") and parent_tx.get("bulk_tokens"):
        return {
            "success": True,
            "bulk_tokens": parent_tx.get("bulk_tokens"),
        }

    meters = parent_tx.get("bulk_meters") or []
    if not meters:
        batch = await db.org_bulk_payments.find_one(
            {"parent_transaction_id": parent_tx["id"]},
            {"_id": 0},
        )
        meters = (batch or {}).get("meters") or []

    if not meters:
        return {"success": False, "message": "No meters found for bulk payment"}

    user = await db.users.find_one({"id": parent_tx["user_id"]}, {"_id": 0})
    customer_name = (user or {}).get("full_name")
    org_id = parent_tx.get("organization_id")
    batch_id = parent_tx.get("bulk_payment_id")
    reference = parent_tx.get("reference")

    tokens: List[Dict[str, Any]] = []
    for index, meter in enumerate(meters):
        child_ref = f"{reference}-{index + 1}"
        fulfillment = await fulfill_utility_purchase(
            provider_code=meter["provider_code"],
            account_number=meter["meter_number"],
            amount=float(meter["amount"]),
            reference=child_ref,
            customer_name=customer_name,
            wait_for_settlement=wait_for_settlement,
        )
        if not fulfillment.get("success") or not fulfillment.get("token"):
            err_msg = fulfillment.get("message", "Bill fulfillment failed")
            settling = fulfillment.get("settling", False)
            if settling:
                return {
                    "success": False,
                    "message": err_msg,
                    "settling": True,
                    "partial_tokens": tokens,
                }
            await db.transactions.update_one(
                {"id": parent_tx["id"]},
                {
                    "$set": {
                        "status": "fulfillment_failed",
                        "fulfillment_error": err_msg,
                        "bulk_tokens": tokens,
                        "partial_fulfillment": bool(tokens),
                    }
                },
            )
            if batch_id:
                await db.org_bulk_payments.update_one(
                    {"id": batch_id},
                    {
                        "$set": {
                            "status": "fulfillment_failed",
                            "tokens": tokens,
                            "fulfillment_error": err_msg,
                        }
                    },
                )
            return {"success": False, "message": err_msg, "partial_tokens": tokens}

        token = fulfillment["token"]
        token_units = fulfillment.get("token_units")
        token_entry = {
            "meter_number": meter["meter_number"],
            "provider_code": meter["provider_code"],
            "amount": meter["amount"],
            "token": token,
            "units": token_units,
        }
        tokens.append(token_entry)

        child_tx = {
            "id": str(uuid.uuid4()),
            "user_id": parent_tx["user_id"],
            "organization_id": org_id,
            "bulk_payment_id": batch_id,
            "parent_transaction_id": parent_tx["id"],
            "provider_code": meter["provider_code"],
            "account_number": meter["meter_number"],
            "amount": meter["amount"],
            "status": "success",
            "token": token,
            "token_units": token_units,
            "bill_fulfilled": True,
            "reference": child_ref,
            "payment_method": "paychangu",
            "currency": "MWK",
            "created_at": datetime.now(timezone.utc).isoformat(),
            "completed_at": datetime.now(timezone.utc).isoformat(),
        }
        stored = prepare_transaction_for_storage(child_tx)
        await db.transactions.insert_one(stored)
        await on_utility_payment_success(child_tx, token_units=token_units)

    await db.transactions.update_one(
        {"id": parent_tx["id"]},
        {
            "$set": {
                "status": "success",
                "bill_fulfilled": True,
                "bulk_tokens": tokens,
                "fulfillment_error": None,
                "payment_settling": False,
                "completed_at": datetime.now(timezone.utc).isoformat(),
            }
        },
    )
    if batch_id:
        await db.org_bulk_payments.update_one(
            {"id": batch_id},
            {
                "$set": {
                    "status": "completed",
                    "tokens": tokens,
                    "processed_at": datetime.now(timezone.utc).isoformat(),
                }
            },
        )

    await db.notifications.insert_one(
        {
            "id": str(uuid.uuid4()),
            "user_id": parent_tx["user_id"],
            "title": "Corporate Payment Complete",
            "message": f"Tokens issued for {len(tokens)} organization meters.",
            "type": "payment_success",
            "data": {
                "transaction_id": parent_tx["id"],
                "bulk_payment_id": batch_id,
                "tokens": tokens,
            },
            "read": False,
            "created_at": datetime.now(timezone.utc).isoformat(),
        }
    )

    logger.info("Bulk org payment %s fulfilled for %s meters", reference, len(tokens))
    return {"success": True, "bulk_tokens": tokens}
