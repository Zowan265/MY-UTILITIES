"""
PayChangu integration routes
"""
from typing import Optional

from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field

from services.paychangu_service import get_billers, get_wallet_balance, validate_bill
from utils.auth import get_current_user
from utils.config import integration_status, is_paychangu_configured

router = APIRouter(prefix="/paychangu", tags=["PayChangu"])


class ValidateBillRequest(BaseModel):
    biller_id: str = Field(..., description="PayChangu biller id, e.g. escom, llwb")
    account_number: str
    amount: Optional[float] = None
    account_type: Optional[str] = None


@router.get("/status")
async def paychangu_status():
    """Integration status (for ops / pre-launch checks)."""
    return {
        "success": True,
        **integration_status(),
    }


@router.get("/billers")
async def list_billers():
    """List utility billers (PayChangu + local providers)."""
    return await get_billers()


@router.get("/wallet-balance")
async def wallet_balance(
    _user: dict = Depends(get_current_user),
):
    """PayChangu collection vs main balance (for ops / debugging settlement)."""
    bal = await get_wallet_balance()
    if not bal.get("success"):
        return {
            **bal,
            "configured": bal.get("configured", is_paychangu_configured()),
            "settlement_hints": [
                bal.get("message") or "Could not load PayChangu wallet balance",
            ],
        }
    main = bal.get("main_balance", 0)
    collection = bal.get("collection_balance", 0)
    hints = []
    if main < 0:
        hints.append(
            f"Main balance is negative (MWK {main:,.0f}). Bill pay uses main_balance only."
        )
    if collection > 0 and main < collection:
        hints.append(
            f"MWK {collection:,.0f} in collection_balance (checkout). "
            "Tokens need spendable main_balance for bills/pay — check dashboard wallet or PayChangu support."
        )
    hints.append(
        "Bank payout to your account follows PayChangu settlement (typically T+1/T+2) after KYC and payout details are approved."
    )
    return {**bal, "settlement_hints": hints}


@router.post("/validate")
async def validate_account(
    request: ValidateBillRequest,
    _user: dict = Depends(get_current_user),
):
    """Validate meter/account before payment."""
    return await validate_bill(
        biller_id=request.biller_id,
        account_number=request.account_number,
        amount=request.amount,
        account_type=request.account_type,
    )
