"""Landlord bulk utility payment helpers (PayChangu, wallet)."""
import logging
import uuid
from datetime import datetime, timezone, timedelta
from typing import Any, Dict, List, Optional

from fastapi import HTTPException

from services.org_payment_service import _calculate_bulk_totals
from services.paychangu_service import fulfill_utility_purchase
from utils.config import PAYMENT_TIMEOUT_MINUTES
from utils.database import db
from utils.fees import calculate_platform_fee, calculate_total_with_fee
from utils.meter_monitoring import on_utility_payment_success
from utils.transaction_crypto import prepare_transaction_for_storage, decrypt_transaction_for_api

logger = logging.getLogger(__name__)

LANDLORD_PAYMENT_METHODS = {"paychangu", "wallet"}


async def _build_landlord_unit_index(landlord_id: str) -> Dict[str, dict]:
    props = await db.landlord_properties.find(
        {"landlord_id": landlord_id, "is_active": True},
        {"_id": 0, "id": 1, "name": 1, "units": 1},
    ).to_list(200)

    index: Dict[str, dict] = {}
    for prop in props:
        for unit in prop.get("units", []):
            meter_number = (unit.get("meter_number") or "").strip()
            if not meter_number:
                continue
            index[unit["id"]] = {
                "unit_id": unit["id"],
                "meter_number": meter_number,
                "provider_code": (unit.get("provider_code") or "ESCOM").strip(),
                "property_id": prop["id"],
                "property_name": prop["name"],
                "unit_name": unit.get("unit_name", ""),
            }
    return index


async def _resolve_landlord_meters(landlord_id: str, items: List[dict]) -> List[dict]:
    if not items:
        raise HTTPException(status_code=400, detail="At least one unit is required")

    unit_index = await _build_landlord_unit_index(landlord_id)
    if not unit_index:
        raise HTTPException(
            status_code=400,
            detail="Add units with meter numbers to your properties before paying",
        )

    resolved: List[dict] = []
    for item in items:
        unit_id = str(item.get("unit_id") or "").strip()
        if not unit_id:
            raise HTTPException(status_code=400, detail="Each payment item needs a unit_id")
        unit = unit_index.get(unit_id)
        if not unit:
            raise HTTPException(
                status_code=400,
                detail=f"Unit {unit_id} was not found on your properties",
            )

        amount = float(item.get("amount") or 0)
        if amount <= 0:
            raise HTTPException(
                status_code=400,
                detail=f"Invalid amount for {unit['unit_name']} ({unit['meter_number']})",
            )

        resolved.append({**unit, "amount": round(amount, 2)})

    return resolved


def _landlord_payment_label(meters: List[dict]) -> str:
    if len(meters) == 1:
        m = meters[0]
        return f"{m['property_name']} — {m['unit_name']}"
    properties = {m["property_name"] for m in meters}
    if len(properties) == 1:
        return f"{meters[0]['property_name']} ({len(meters)} units)"
    return f"{len(meters)} rental units"


async def create_paychangu_bulk_payment(
    landlord_id: str,
    items: List[dict],
    user_id: str,
) -> dict:
    meters = await _resolve_landlord_meters(landlord_id, items)
    totals = _calculate_bulk_totals(meters)

    batch_id = str(uuid.uuid4())
    tx_id = str(uuid.uuid4())
    reference = f"LLD{datetime.now(timezone.utc).strftime('%Y%m%d%H%M%S')}{tx_id[:8].upper()}"
    payment_expires_at = (
        datetime.now(timezone.utc) + timedelta(minutes=PAYMENT_TIMEOUT_MINUTES)
    ).isoformat()

    batch = {
        "id": batch_id,
        "landlord_id": landlord_id,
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
    await db.landlord_bulk_payments.insert_one(batch)

    first_meter = meters[0]
    parent_tx = {
        "id": tx_id,
        "user_id": user_id,
        "landlord_id": landlord_id,
        "bulk_payment_id": batch_id,
        "is_landlord_bulk": True,
        "bulk_meters": meters,
        "provider_code": first_meter["provider_code"],
        "account_number": _landlord_payment_label(meters),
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
        "meter_count": len(meters),
        **totals,
    }


async def create_wallet_bulk_payment(
    landlord_id: str,
    items: List[dict],
    user_id: str,
    *,
    customer_name: Optional[str] = None,
) -> dict:
    from routes.wallet import add_wallet_transaction, get_or_create_wallet

    meters = await _resolve_landlord_meters(landlord_id, items)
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

    tokens: List[dict] = []
    child_transactions: List[dict] = []
    batch_id = str(uuid.uuid4())
    batch_reference = f"LW{datetime.now(timezone.utc).strftime('%Y%m%d%H%M%S')}{batch_id[:8].upper()}"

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
                    "unit_name": meter["unit_name"],
                    "provider_code": meter["provider_code"],
                    "completed_meters": tokens,
                },
            )

        token = fulfillment["token"]
        token_units = fulfillment.get("token_units")
        tokens.append(
            {
                "unit_id": meter["unit_id"],
                "property_name": meter["property_name"],
                "unit_name": meter["unit_name"],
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
            "landlord_id": landlord_id,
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
        f"Landlord bulk payment — {len(meters)} units",
        batch_reference,
        totals["fee"],
    )

    await db.landlord_bulk_payments.insert_one(
        {
            "id": batch_id,
            "landlord_id": landlord_id,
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
            "title": "Rental Utilities Paid",
            "message": (
                f"Paid MWK {totals['subtotal']:,.0f} for {len(meters)} units "
                "from your wallet. Tokens are ready."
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
        "meter_count": len(meters),
        **totals,
    }


async def fulfill_landlord_bulk_payment(
    parent_tx: dict,
    *,
    wait_for_settlement: bool = True,
) -> dict:
    """Fulfill all meters on a paid landlord PayChangu bulk checkout."""
    if parent_tx.get("bill_fulfilled") and parent_tx.get("bulk_tokens"):
        return {
            "success": True,
            "bulk_tokens": parent_tx.get("bulk_tokens"),
        }

    meters = parent_tx.get("bulk_meters") or []
    if not meters:
        batch = await db.landlord_bulk_payments.find_one(
            {"parent_transaction_id": parent_tx["id"]},
            {"_id": 0},
        )
        meters = (batch or {}).get("meters") or []

    if not meters:
        return {"success": False, "message": "No meters found for bulk payment"}

    user = await db.users.find_one({"id": parent_tx["user_id"]}, {"_id": 0})
    customer_name = (user or {}).get("full_name")
    landlord_id = parent_tx.get("landlord_id")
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
                await db.landlord_bulk_payments.update_one(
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
            "unit_id": meter.get("unit_id"),
            "property_name": meter.get("property_name"),
            "unit_name": meter.get("unit_name"),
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
            "landlord_id": landlord_id,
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
        await db.landlord_bulk_payments.update_one(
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
            "title": "Rental Utilities Paid",
            "message": f"Tokens issued for {len(tokens)} rental units.",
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

    logger.info("Bulk landlord payment %s fulfilled for %s units", reference, len(tokens))
    return {"success": True, "bulk_tokens": tokens}
