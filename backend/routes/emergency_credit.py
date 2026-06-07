"""
Emergency Credit Routes
Line of credit disbursed via PayChangu main balance; auto-repaid on next purchase (21-day term).
"""
from fastapi import APIRouter, HTTPException, Depends

from models.schemas import EmergencyCreditRequest, EmergencyCreditRepay
from utils.database import db
from utils.auth import get_current_user
from services.emergency_credit_service import (
    CREDIT_TERM_DAYS,
    _compute_eligibility,
    get_outstanding_credit,
    compute_checkout_with_credit,
    apply_credit_repayment,
    disburse_emergency_credit,
)

router = APIRouter(prefix="/emergency-credit", tags=["Emergency Credit"])


@router.get("/eligibility")
async def check_eligibility(current_user: dict = Depends(get_current_user)):
    eligibility = await _compute_eligibility(current_user["id"])
    outstanding = await get_outstanding_credit(current_user["id"])
    return {**eligibility, "outstanding": outstanding}


@router.get("/outstanding")
async def outstanding_credit(current_user: dict = Depends(get_current_user)):
    return await get_outstanding_credit(current_user["id"])


@router.get("/checkout-preview")
async def checkout_preview(amount: float, current_user: dict = Depends(get_current_user)):
    """Preview how outstanding credit affects the next purchase total."""
    if amount < 100:
        raise HTTPException(status_code=400, detail="Minimum utility amount is MWK 100")
    return await compute_checkout_with_credit(current_user["id"], amount)


@router.get("")
async def list_credits(current_user: dict = Depends(get_current_user)):
    credits = await db.emergency_credits.find(
        {"user_id": current_user["id"]},
        {"_id": 0},
    ).sort("created_at", -1).to_list(20)
    return credits


@router.post("/request")
async def request_credit(
    request: EmergencyCreditRequest,
    current_user: dict = Depends(get_current_user),
):
    customer_name = current_user.get("full_name")
    result = await disburse_emergency_credit(
        user_id=current_user["id"],
        provider_code=request.provider_code,
        account_number=request.account_number,
        amount=request.amount,
        customer_name=customer_name,
        reason=request.reason,
    )
    if not result.get("success"):
        raise HTTPException(status_code=400, detail=result.get("message", "Credit request failed"))
    return result


@router.post("/repay")
async def repay_credit(
    repay: EmergencyCreditRepay,
    current_user: dict = Depends(get_current_user),
):
    """Manual repayment (optional — normally repaid automatically on next purchase)."""
    credit = await db.emergency_credits.find_one(
        {"id": repay.credit_id, "user_id": current_user["id"]},
        {"_id": 0},
    )
    if not credit:
        raise HTTPException(status_code=404, detail="Credit not found")

    remaining = credit["amount"] - credit.get("amount_repaid", 0)
    if repay.amount <= 0 or repay.amount > remaining:
        raise HTTPException(status_code=400, detail=f"Repay between MWK 1 and MWK {remaining:,.0f}")

    result = await apply_credit_repayment(
        user_id=current_user["id"],
        credit_id=repay.credit_id,
        amount=repay.amount,
        source_transaction_id="manual",
        source_reference=f"MANUAL-{repay.credit_id[:8]}",
    )
    return {
        "success": True,
        "amount_repaid": result.get("amount_applied"),
        "status": result.get("status"),
        "remaining": result.get("remaining"),
    }
