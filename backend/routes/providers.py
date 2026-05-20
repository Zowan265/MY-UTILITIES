"""
Provider Routes
"""
from typing import List
from fastapi import APIRouter, HTTPException, Depends

from models.schemas import Provider, SavedAccount, SavedAccountCreate
from utils.database import db
from utils.auth import get_current_user

router = APIRouter(tags=["Providers"])


@router.get("/providers", response_model=List[Provider])
async def get_providers():
    """Get all active utility providers"""
    # Treat missing is_active as active (legacy seed data)
    providers = await db.providers.find({"is_active": {"$ne": False}}, {"_id": 0}).to_list(100)
    return providers


@router.get("/providers/{code}", response_model=Provider)
async def get_provider(code: str):
    """Get provider by code"""
    provider = await db.providers.find_one({"code": code}, {"_id": 0})
    if not provider:
        raise HTTPException(status_code=404, detail="Provider not found")
    return Provider(**provider)


# ============== SAVED ACCOUNTS ==============

@router.post("/accounts", response_model=SavedAccount)
async def create_saved_account(
    account: SavedAccountCreate,
    current_user: dict = Depends(get_current_user)
):
    """Save a meter/account number"""
    saved_account = SavedAccount(
        user_id=current_user["id"],
        **account.model_dump()
    )
    await db.saved_accounts.insert_one(saved_account.model_dump())
    return saved_account


@router.get("/accounts", response_model=List[SavedAccount])
async def get_saved_accounts(current_user: dict = Depends(get_current_user)):
    """Get all saved accounts for current user"""
    accounts = await db.saved_accounts.find(
        {"user_id": current_user["id"]}, 
        {"_id": 0}
    ).to_list(100)
    return accounts


@router.delete("/accounts/{account_id}")
async def delete_saved_account(
    account_id: str,
    current_user: dict = Depends(get_current_user)
):
    """Delete a saved account"""
    result = await db.saved_accounts.delete_one({
        "id": account_id,
        "user_id": current_user["id"]
    })
    if result.deleted_count == 0:
        raise HTTPException(status_code=404, detail="Account not found")
    return {"success": True}
