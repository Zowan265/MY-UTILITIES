"""
Trusted beneficiaries for fraud protection.
"""
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException

from models.schemas import TrustedBeneficiary
from utils.auth import get_current_user
from utils.database import db

router = APIRouter(prefix="/beneficiaries", tags=["Beneficiaries"])


@router.get("")
async def list_beneficiaries(current_user: dict = Depends(get_current_user)):
    items = await db.trusted_beneficiaries.find(
        {"user_id": current_user["id"]},
        {"_id": 0},
    ).to_list(100)
    return items


@router.post("")
async def add_beneficiary(
    meter_number: str,
    provider_code: str,
    nickname: str,
    customer_name: Optional[str] = None,
    current_user: dict = Depends(get_current_user),
):
    existing = await db.trusted_beneficiaries.find_one(
        {
            "user_id": current_user["id"],
            "meter_number": meter_number,
            "provider_code": provider_code,
        }
    )
    if existing:
        raise HTTPException(status_code=400, detail="Beneficiary already exists")

    beneficiary = TrustedBeneficiary(
        user_id=current_user["id"],
        meter_number=meter_number.strip(),
        provider_code=provider_code.strip(),
        nickname=nickname.strip(),
        customer_name=customer_name,
        is_verified=True,
    )
    await db.trusted_beneficiaries.insert_one(beneficiary.model_dump())
    return {"success": True, "beneficiary": beneficiary.model_dump()}


@router.delete("/{beneficiary_id}")
async def remove_beneficiary(
    beneficiary_id: str,
    current_user: dict = Depends(get_current_user),
):
    result = await db.trusted_beneficiaries.delete_one(
        {"id": beneficiary_id, "user_id": current_user["id"]}
    )
    if result.deleted_count == 0:
        raise HTTPException(status_code=404, detail="Beneficiary not found")
    return {"success": True}
