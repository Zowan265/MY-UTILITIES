"""
Provider Routes
"""
from typing import List
from fastapi import APIRouter, HTTPException, Depends

from models.schemas import Provider, SavedAccount, SavedAccountCreate
from utils.database import db
from utils.auth import get_current_user
from utils.field_encryption import decrypt_value, encrypt_value, is_encrypted

router = APIRouter(tags=["Providers"])


def _decrypt_saved_account(account: dict) -> dict:
    """Return a saved-account dict with plaintext account_number for the API."""
    doc = dict(account)
    plain = decrypt_value(doc.get("account_number", "")) or ""
    doc["account_number"] = plain
    nickname = (doc.get("nickname") or "").strip()
    # Auto-saved nicknames built while ciphertext leaked look like "ESCOM - enc:" / garbage.
    if not nickname or is_encrypted(nickname) or "enc:v1:" in nickname:
        code = doc.get("provider_code") or "Meter"
        suffix = plain[-4:] if len(plain) >= 4 else plain
        doc["nickname"] = f"{code} - {suffix}" if suffix else code
    return doc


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
    plain_account = decrypt_value(account.account_number) or (account.account_number or "").strip()
    if not plain_account:
        raise HTTPException(status_code=400, detail="Account number is required")

    nickname = (account.nickname or "").strip()
    if not nickname:
        nickname = f"{account.provider_code} - {plain_account[-4:]}"

    saved_account = SavedAccount(
        user_id=current_user["id"],
        provider_code=account.provider_code,
        account_number=encrypt_value(plain_account),
        nickname=nickname,
        location=account.location,
    )
    stored = saved_account.model_dump()
    await db.saved_accounts.insert_one(stored)
    return SavedAccount(**_decrypt_saved_account(stored))


@router.get("/accounts", response_model=List[SavedAccount])
async def get_saved_accounts(current_user: dict = Depends(get_current_user)):
    """Get all saved accounts for current user"""
    accounts = await db.saved_accounts.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).to_list(100)
    return [_decrypt_saved_account(a) for a in accounts]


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
