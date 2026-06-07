"""
Family Utility Management Routes
Household accounts with roles, shared meters, and spending budgets.
"""
import uuid
from datetime import datetime, timezone
from fastapi import APIRouter, HTTPException, Depends

from models.schemas import FamilyCreate, FamilyMemberAdd, FamilyMeterAdd
from utils.database import db
from utils.auth import get_current_user

router = APIRouter(prefix="/families", tags=["Family Management"])

VALID_ROLES = ["admin", "member", "child"]


@router.get("")
async def list_families(current_user: dict = Depends(get_current_user)):
    families = await db.families.find(
        {"members.user_id": current_user["id"], "is_active": True},
        {"_id": 0}
    ).to_list(20)
    return families


@router.post("")
async def create_family(
    request: FamilyCreate,
    current_user: dict = Depends(get_current_user)
):
    family = {
        "id": str(uuid.uuid4()),
        "name": request.name,
        "description": request.description,
        "owner_id": current_user["id"],
        "members": [{
            "user_id": current_user["id"],
            "name": current_user.get("full_name", ""),
            "phone": current_user.get("phone", ""),
            "role": "admin",
            "joined_at": datetime.now(timezone.utc).isoformat(),
        }],
        "meters": [],
        "monthly_budget": None,
        "is_active": True,
        "created_at": datetime.now(timezone.utc).isoformat(),
    }
    await db.families.insert_one(family)
    return {"success": True, "family": {k: v for k, v in family.items()}}


@router.post("/{family_id}/members")
async def add_member(
    family_id: str,
    request: FamilyMemberAdd,
    current_user: dict = Depends(get_current_user)
):
    family = await db.families.find_one({"id": family_id, "is_active": True}, {"_id": 0})
    if not family:
        raise HTTPException(status_code=404, detail="Family not found")

    is_admin = any(
        m.get("user_id") == current_user["id"] and m.get("role") == "admin"
        for m in family.get("members", [])
    )
    if not is_admin:
        raise HTTPException(status_code=403, detail="Only family admins can add members")

    if request.role not in VALID_ROLES:
        raise HTTPException(status_code=400, detail=f"Role must be one of: {', '.join(VALID_ROLES)}")

    existing_user = await db.users.find_one({"phone": request.phone}, {"_id": 0})
    member = {
        "user_id": existing_user["id"] if existing_user else None,
        "name": request.name,
        "phone": request.phone,
        "role": request.role,
        "joined_at": datetime.now(timezone.utc).isoformat(),
    }

    await db.families.update_one(
        {"id": family_id},
        {"$push": {"members": member}}
    )
    return {"success": True, "member": member}


@router.post("/{family_id}/meters")
async def add_meter(
    family_id: str,
    request: FamilyMeterAdd,
    current_user: dict = Depends(get_current_user)
):
    family = await db.families.find_one({"id": family_id, "is_active": True}, {"_id": 0})
    if not family:
        raise HTTPException(status_code=404, detail="Family not found")

    is_member = any(m.get("user_id") == current_user["id"] for m in family.get("members", []))
    if not is_member:
        raise HTTPException(status_code=403, detail="Not a family member")

    meter = {
        "id": str(uuid.uuid4()),
        "meter_number": request.meter_number,
        "provider_code": request.provider_code,
        "nickname": request.nickname,
        "monthly_budget": request.monthly_budget,
        "added_by": current_user["id"],
        "added_at": datetime.now(timezone.utc).isoformat(),
    }

    await db.families.update_one(
        {"id": family_id},
        {"$push": {"meters": meter}}
    )
    return {"success": True, "meter": meter}


@router.get("/{family_id}/spending")
async def family_spending(family_id: str, current_user: dict = Depends(get_current_user)):
    """Aggregate spending across family meters for the current month."""
    family = await db.families.find_one({"id": family_id, "is_active": True}, {"_id": 0})
    if not family:
        raise HTTPException(status_code=404, detail="Family not found")

    is_member = any(m.get("user_id") == current_user["id"] for m in family.get("members", []))
    if not is_member:
        raise HTTPException(status_code=403, detail="Not a family member")

    member_ids = [m["user_id"] for m in family.get("members", []) if m.get("user_id")]
    now = datetime.now(timezone.utc)
    month_start = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0).isoformat()

    txs = await db.transactions.find(
        {
            "user_id": {"$in": member_ids},
            "status": "completed",
            "created_at": {"$gte": month_start},
        },
        {"_id": 0, "amount": 1, "provider_code": 1, "user_id": 1}
    ).to_list(500)

    total = sum(t.get("amount", 0) for t in txs)
    by_provider = {}
    for t in txs:
        code = t.get("provider_code", "OTHER")
        by_provider[code] = by_provider.get(code, 0) + t.get("amount", 0)

    return {
        "family_id": family_id,
        "family_name": family["name"],
        "month_total": total,
        "monthly_budget": family.get("monthly_budget"),
        "by_provider": by_provider,
        "transaction_count": len(txs),
        "member_count": len(family.get("members", [])),
        "meter_count": len(family.get("meters", [])),
    }
