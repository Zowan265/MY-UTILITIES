"""
PayChangu integration routes
"""
from typing import Optional

from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field

from services.paychangu_service import get_billers, validate_bill
from utils.auth import get_current_user
from utils.config import integration_status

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
