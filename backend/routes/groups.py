"""
Group/Community Payment Routes
"""
import uuid
from datetime import datetime, timezone
from typing import Optional
from fastapi import APIRouter, HTTPException, Depends

from ..models.schemas import PaymentGroup, GroupContribution
from ..utils.database import db
from ..utils.auth import get_current_user

router = APIRouter(prefix="/groups", tags=["Groups"])


@router.post("")
async def create_payment_group(
    name: str,
    description: Optional[str] = None,
    group_type: str = "household",
    split_method: str = "equal",
    current_user: dict = Depends(get_current_user)
):
    """Create a new payment group"""
    group = PaymentGroup(
        name=name,
        description=description,
        group_type=group_type,
        created_by=current_user["id"],
        members=[{
            "user_id": current_user["id"],
            "name": current_user.get("full_name", ""),
            "phone": current_user.get("phone", ""),
            "share_percentage": 100,
            "is_admin": True
        }],
        split_method=split_method
    )
    
    await db.payment_groups.insert_one(group.model_dump())
    return {"success": True, "group": group.model_dump()}


@router.get("")
async def get_my_groups(current_user: dict = Depends(get_current_user)):
    """Get all groups user is a member of"""
    groups = await db.payment_groups.find(
        {"members.user_id": current_user["id"], "is_active": True},
        {"_id": 0}
    ).to_list(50)
    return groups


@router.post("/{group_id}/members")
async def add_group_member(
    group_id: str,
    name: str,
    phone: str,
    share_percentage: Optional[float] = None,
    current_user: dict = Depends(get_current_user)
):
    """Add a member to a group"""
    group = await db.payment_groups.find_one({"id": group_id})
    if not group:
        raise HTTPException(status_code=404, detail="Group not found")
    
    is_admin = any(m.get("user_id") == current_user["id"] and m.get("is_admin") for m in group.get("members", []))
    if not is_admin:
        raise HTTPException(status_code=403, detail="Only group admins can add members")
    
    existing_user = await db.users.find_one({"phone": phone})
    user_id = existing_user["id"] if existing_user else None
    
    new_member = {
        "user_id": user_id,
        "name": name,
        "phone": phone,
        "share_percentage": share_percentage,
        "is_admin": False,
        "added_at": datetime.now(timezone.utc).isoformat()
    }
    
    await db.payment_groups.update_one(
        {"id": group_id},
        {"$push": {"members": new_member}}
    )
    
    return {"success": True, "member": new_member}


@router.post("/{group_id}/meters")
async def add_group_meter(
    group_id: str,
    meter_number: str,
    provider_code: str,
    name: str,
    current_user: dict = Depends(get_current_user)
):
    """Add a meter to a group for shared payments"""
    group = await db.payment_groups.find_one({"id": group_id})
    if not group:
        raise HTTPException(status_code=404, detail="Group not found")
    
    new_meter = {
        "meter_number": meter_number,
        "provider_code": provider_code,
        "name": name,
        "added_at": datetime.now(timezone.utc).isoformat()
    }
    
    await db.payment_groups.update_one(
        {"id": group_id},
        {"$push": {"meters": new_meter}}
    )
    
    return {"success": True, "meter": new_meter}


@router.post("/{group_id}/contributions")
async def create_group_contribution(
    group_id: str,
    meter_number: str,
    provider_code: str,
    total_amount: float,
    due_date: Optional[str] = None,
    current_user: dict = Depends(get_current_user)
):
    """Create a contribution request for group members"""
    group = await db.payment_groups.find_one({"id": group_id})
    if not group:
        raise HTTPException(status_code=404, detail="Group not found")
    
    members = group.get("members", [])
    split_method = group.get("split_method", "equal")
    
    contributions = []
    if split_method == "equal":
        share = total_amount / len(members) if members else total_amount
        for member in members:
            contributions.append({
                "user_id": member.get("user_id"),
                "name": member.get("name"),
                "phone": member.get("phone"),
                "amount": round(share, 2),
                "status": "pending",
                "paid_at": None
            })
    else:
        for member in members:
            share_pct = member.get("share_percentage", 0) / 100
            contributions.append({
                "user_id": member.get("user_id"),
                "name": member.get("name"),
                "phone": member.get("phone"),
                "amount": round(total_amount * share_pct, 2),
                "status": "pending",
                "paid_at": None
            })
    
    contribution = GroupContribution(
        group_id=group_id,
        meter_number=meter_number,
        provider_code=provider_code,
        total_amount=total_amount,
        contributions=contributions,
        due_date=due_date
    )
    
    await db.group_contributions.insert_one(contribution.model_dump())
    return {"success": True, "contribution": contribution.model_dump()}


@router.get("/{group_id}/contributions")
async def get_group_contributions(group_id: str, current_user: dict = Depends(get_current_user)):
    """Get all contributions for a group"""
    contributions = await db.group_contributions.find(
        {"group_id": group_id},
        {"_id": 0}
    ).sort("created_at", -1).to_list(100)
    return contributions
