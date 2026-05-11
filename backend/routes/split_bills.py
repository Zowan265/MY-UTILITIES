"""
Split Bills Routes
- Create bill splitting groups
- Track contributions
- Request payments from members
- Settlement tracking
"""
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from typing import Optional, List
from datetime import datetime, timezone
import uuid

router = APIRouter(prefix="/split-bills", tags=["Split Bills"])

# Models
class SplitGroupCreate(BaseModel):
    name: str
    description: Optional[str] = None
    members: List[str]  # List of phone numbers

class SplitBillCreate(BaseModel):
    group_id: str
    provider_code: str
    account_number: str
    total_amount: float
    description: Optional[str] = None
    split_type: str = "equal"  # equal, custom, percentage
    custom_splits: Optional[dict] = None  # {user_id: amount}

class ContributionCreate(BaseModel):
    split_bill_id: str
    amount: float

# Dependency injection
db = None
get_current_user = None

def init_router(database, auth_dependency):
    global db, get_current_user
    db = database
    get_current_user = auth_dependency
    return router

# Routes - Groups
@router.get("/groups")
async def get_my_groups(current_user: dict = Depends(lambda: get_current_user)):
    """Get all split bill groups user is part of"""
    groups = await db.split_groups.find(
        {"members.user_id": current_user["id"]},
        {"_id": 0}
    ).to_list(100)
    
    return groups

@router.post("/groups")
async def create_group(
    group: SplitGroupCreate,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Create a new split bill group"""
    if len(group.members) < 1:
        raise HTTPException(status_code=400, detail="At least one member required")
    
    # Find all members by phone
    members = []
    not_found = []
    
    for phone in group.members:
        user = await db.users.find_one({"phone": phone}, {"_id": 0, "id": 1, "full_name": 1, "phone": 1})
        if user:
            members.append({
                "user_id": user["id"],
                "full_name": user["full_name"],
                "phone": user["phone"],
                "role": "member",
                "joined_at": datetime.now(timezone.utc).isoformat()
            })
        else:
            not_found.append(phone)
    
    # Add creator as admin
    members.append({
        "user_id": current_user["id"],
        "full_name": current_user["full_name"],
        "phone": current_user["phone"],
        "role": "admin",
        "joined_at": datetime.now(timezone.utc).isoformat()
    })
    
    group_id = str(uuid.uuid4())
    
    group_doc = {
        "id": group_id,
        "name": group.name,
        "description": group.description,
        "members": members,
        "created_by": current_user["id"],
        "created_at": datetime.now(timezone.utc).isoformat(),
        "total_bills": 0,
        "total_amount": 0
    }
    
    await db.split_groups.insert_one(group_doc)
    group_doc.pop("_id", None)
    
    return {
        "success": True,
        "group": group_doc,
        "members_not_found": not_found
    }

@router.get("/groups/{group_id}")
async def get_group_details(
    group_id: str,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Get group details with bills"""
    group = await db.split_groups.find_one(
        {"id": group_id, "members.user_id": current_user["id"]},
        {"_id": 0}
    )
    
    if not group:
        raise HTTPException(status_code=404, detail="Group not found")
    
    # Get active bills
    bills = await db.split_bills.find(
        {"group_id": group_id},
        {"_id": 0}
    ).sort("created_at", -1).limit(20).to_list(20)
    
    return {
        **group,
        "bills": bills
    }

@router.post("/groups/{group_id}/members")
async def add_group_member(
    group_id: str,
    phone: str,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Add member to group"""
    group = await db.split_groups.find_one(
        {"id": group_id, "created_by": current_user["id"]},
        {"_id": 0}
    )
    
    if not group:
        raise HTTPException(status_code=404, detail="Group not found or not admin")
    
    # Find user
    user = await db.users.find_one({"phone": phone}, {"_id": 0})
    if not user:
        raise HTTPException(status_code=404, detail="User not found")
    
    # Check if already member
    if any(m["user_id"] == user["id"] for m in group["members"]):
        raise HTTPException(status_code=400, detail="User is already a member")
    
    new_member = {
        "user_id": user["id"],
        "full_name": user["full_name"],
        "phone": user["phone"],
        "role": "member",
        "joined_at": datetime.now(timezone.utc).isoformat()
    }
    
    await db.split_groups.update_one(
        {"id": group_id},
        {"$push": {"members": new_member}}
    )
    
    return {"success": True, "member": new_member}

@router.delete("/groups/{group_id}/members/{user_id}")
async def remove_group_member(
    group_id: str,
    user_id: str,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Remove member from group"""
    group = await db.split_groups.find_one(
        {"id": group_id, "created_by": current_user["id"]},
        {"_id": 0}
    )
    
    if not group:
        raise HTTPException(status_code=404, detail="Group not found or not admin")
    
    if user_id == current_user["id"]:
        raise HTTPException(status_code=400, detail="Cannot remove yourself")
    
    await db.split_groups.update_one(
        {"id": group_id},
        {"$pull": {"members": {"user_id": user_id}}}
    )
    
    return {"success": True}

# Routes - Bills
@router.post("/bills")
async def create_split_bill(
    bill: SplitBillCreate,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Create a new bill to split"""
    # Verify group membership
    group = await db.split_groups.find_one(
        {"id": bill.group_id, "members.user_id": current_user["id"]},
        {"_id": 0}
    )
    
    if not group:
        raise HTTPException(status_code=404, detail="Group not found")
    
    # Calculate splits
    member_count = len(group["members"])
    splits = {}
    
    if bill.split_type == "equal":
        per_person = round(bill.total_amount / member_count, 2)
        for member in group["members"]:
            splits[member["user_id"]] = {
                "amount": per_person,
                "paid": 0,
                "status": "pending"
            }
    elif bill.split_type == "custom" and bill.custom_splits:
        for user_id, amount in bill.custom_splits.items():
            splits[user_id] = {
                "amount": amount,
                "paid": 0,
                "status": "pending"
            }
    else:
        raise HTTPException(status_code=400, detail="Invalid split configuration")
    
    bill_id = str(uuid.uuid4())
    
    bill_doc = {
        "id": bill_id,
        "group_id": bill.group_id,
        "group_name": group["name"],
        "provider_code": bill.provider_code,
        "account_number": bill.account_number,
        "total_amount": bill.total_amount,
        "description": bill.description,
        "split_type": bill.split_type,
        "splits": splits,
        "total_collected": 0,
        "status": "collecting",  # collecting, paid, cancelled
        "created_by": current_user["id"],
        "created_at": datetime.now(timezone.utc).isoformat()
    }
    
    await db.split_bills.insert_one(bill_doc)
    
    # Update group stats
    await db.split_groups.update_one(
        {"id": bill.group_id},
        {"$inc": {"total_bills": 1, "total_amount": bill.total_amount}}
    )
    
    # Create notifications for members
    for member in group["members"]:
        if member["user_id"] != current_user["id"]:
            await db.notifications.insert_one({
                "id": str(uuid.uuid4()),
                "user_id": member["user_id"],
                "title": "New Split Bill",
                "message": f"{current_user['full_name']} created a bill for {group['name']}: MWK {splits[member['user_id']]['amount']:,.0f}",
                "type": "split_bill",
                "data": {"bill_id": bill_id, "amount": splits[member["user_id"]]["amount"]},
                "read": False,
                "created_at": datetime.now(timezone.utc).isoformat()
            })
    
    bill_doc.pop("_id", None)
    return {"success": True, "bill": bill_doc}

@router.get("/bills/{bill_id}")
async def get_bill_details(
    bill_id: str,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Get bill details with payment status"""
    bill = await db.split_bills.find_one({"id": bill_id}, {"_id": 0})
    
    if not bill:
        raise HTTPException(status_code=404, detail="Bill not found")
    
    # Get group to verify membership
    group = await db.split_groups.find_one(
        {"id": bill["group_id"], "members.user_id": current_user["id"]},
        {"_id": 0}
    )
    
    if not group:
        raise HTTPException(status_code=403, detail="Not a member of this group")
    
    # Add member names to splits
    splits_with_names = {}
    for member in group["members"]:
        if member["user_id"] in bill["splits"]:
            splits_with_names[member["user_id"]] = {
                **bill["splits"][member["user_id"]],
                "full_name": member["full_name"],
                "phone": member["phone"]
            }
    
    return {
        **bill,
        "splits": splits_with_names,
        "my_share": bill["splits"].get(current_user["id"], {})
    }

@router.post("/bills/{bill_id}/contribute")
async def contribute_to_bill(
    bill_id: str,
    contribution: ContributionCreate,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Contribute to a split bill from wallet"""
    bill = await db.split_bills.find_one({"id": bill_id}, {"_id": 0})
    
    if not bill:
        raise HTTPException(status_code=404, detail="Bill not found")
    
    if bill["status"] != "collecting":
        raise HTTPException(status_code=400, detail="Bill is not accepting contributions")
    
    user_split = bill["splits"].get(current_user["id"])
    if not user_split:
        raise HTTPException(status_code=403, detail="You are not part of this bill")
    
    remaining = user_split["amount"] - user_split["paid"]
    if contribution.amount > remaining:
        raise HTTPException(status_code=400, detail=f"Maximum contribution is MWK {remaining:,.0f}")
    
    # Check wallet balance
    wallet = await db.wallets.find_one({"user_id": current_user["id"]}, {"_id": 0})
    if not wallet or wallet.get("balance", 0) < contribution.amount:
        raise HTTPException(status_code=400, detail="Insufficient wallet balance")
    
    # Deduct from wallet
    await db.wallets.update_one(
        {"user_id": current_user["id"]},
        {"$inc": {"balance": -contribution.amount}}
    )
    
    # Update bill
    new_paid = user_split["paid"] + contribution.amount
    new_status = "paid" if new_paid >= user_split["amount"] else "partial"
    
    await db.split_bills.update_one(
        {"id": bill_id},
        {
            "$set": {
                f"splits.{current_user['id']}.paid": new_paid,
                f"splits.{current_user['id']}.status": new_status
            },
            "$inc": {"total_collected": contribution.amount}
        }
    )
    
    # Record contribution
    await db.split_contributions.insert_one({
        "id": str(uuid.uuid4()),
        "bill_id": bill_id,
        "user_id": current_user["id"],
        "amount": contribution.amount,
        "created_at": datetime.now(timezone.utc).isoformat()
    })
    
    # Check if fully collected
    updated_bill = await db.split_bills.find_one({"id": bill_id}, {"_id": 0})
    if updated_bill["total_collected"] >= updated_bill["total_amount"]:
        await db.split_bills.update_one(
            {"id": bill_id},
            {"$set": {"status": "collected"}}
        )
    
    return {
        "success": True,
        "amount_paid": contribution.amount,
        "total_paid": new_paid,
        "remaining": user_split["amount"] - new_paid,
        "new_wallet_balance": wallet["balance"] - contribution.amount
    }

@router.post("/bills/{bill_id}/pay")
async def pay_split_bill(
    bill_id: str,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Pay the utility bill once fully collected"""
    bill = await db.split_bills.find_one({"id": bill_id}, {"_id": 0})
    
    if not bill:
        raise HTTPException(status_code=404, detail="Bill not found")
    
    if bill["created_by"] != current_user["id"]:
        raise HTTPException(status_code=403, detail="Only the bill creator can pay")
    
    if bill["total_collected"] < bill["total_amount"]:
        raise HTTPException(status_code=400, detail="Bill not fully collected yet")
    
    if bill["status"] == "paid":
        raise HTTPException(status_code=400, detail="Bill already paid")
    
    # Process payment (create transaction)
    import random
    token = ''.join([str(random.randint(0, 9)) for _ in range(20)])
    
    txn_id = str(uuid.uuid4())
    reference = f"SPLIT{datetime.now().strftime('%Y%m%d%H%M%S')}"
    
    transaction = {
        "id": txn_id,
        "user_id": current_user["id"],
        "provider_code": bill["provider_code"],
        "account_number": bill["account_number"],
        "amount": bill["total_amount"],
        "fee": 0,  # No extra fee for split bill payment
        "status": "success",
        "token": token,
        "token_units": round(bill["total_amount"] / 50, 2),
        "reference": reference,
        "payment_method": "split_bill",
        "split_bill_id": bill_id,
        "created_at": datetime.now(timezone.utc).isoformat(),
        "completed_at": datetime.now(timezone.utc).isoformat()
    }
    await db.transactions.insert_one(transaction)
    
    # Update bill status
    await db.split_bills.update_one(
        {"id": bill_id},
        {"$set": {
            "status": "paid",
            "transaction_id": txn_id,
            "token": token,
            "paid_at": datetime.now(timezone.utc).isoformat()
        }}
    )
    
    # Notify all members
    group = await db.split_groups.find_one({"id": bill["group_id"]}, {"_id": 0})
    for member in group["members"]:
        await db.notifications.insert_one({
            "id": str(uuid.uuid4()),
            "user_id": member["user_id"],
            "title": "Split Bill Paid!",
            "message": f"The split bill for {bill['provider_code']} has been paid. Token: {token}",
            "type": "payment_success",
            "data": {"bill_id": bill_id, "token": token, "transaction_id": txn_id},
            "read": False,
            "created_at": datetime.now(timezone.utc).isoformat()
        })
    
    return {
        "success": True,
        "transaction_id": txn_id,
        "token": token,
        "reference": reference
    }

@router.get("/my-pending")
async def get_my_pending_contributions(current_user: dict = Depends(lambda: get_current_user)):
    """Get all pending bill contributions for user"""
    # Find all bills where user has pending contribution
    bills = await db.split_bills.find(
        {
            f"splits.{current_user['id']}.status": {"$in": ["pending", "partial"]},
            "status": "collecting"
        },
        {"_id": 0}
    ).to_list(50)
    
    pending = []
    for bill in bills:
        user_split = bill["splits"].get(current_user["id"], {})
        pending.append({
            "bill_id": bill["id"],
            "group_name": bill["group_name"],
            "provider_code": bill["provider_code"],
            "total_amount": bill["total_amount"],
            "my_share": user_split.get("amount", 0),
            "my_paid": user_split.get("paid", 0),
            "my_remaining": user_split.get("amount", 0) - user_split.get("paid", 0),
            "created_at": bill["created_at"]
        })
    
    return pending
