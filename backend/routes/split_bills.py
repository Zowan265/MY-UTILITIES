"""
Split Bills Routes - Create groups and split utility bills
"""
from fastapi import APIRouter, HTTPException, Depends
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from pydantic import BaseModel
from typing import Optional, List
from datetime import datetime, timezone
import uuid
import os
from motor.motor_asyncio import AsyncIOMotorClient
from jose import jwt, JWTError
from utils.meter_monitoring import on_utility_payment_success
from services.paychangu_service import fulfill_utility_purchase

router = APIRouter(prefix="/split-bills", tags=["Split Bills"])

mongo_url = os.environ.get('MONGO_URL', 'mongodb://localhost:27017')
client = AsyncIOMotorClient(mongo_url)
db = client[os.environ.get('DB_NAME', 'test_database')]

JWT_SECRET = os.environ.get('JWT_SECRET', 'myutilities_secret_key_2024')
JWT_ALGORITHM = "HS256"
security = HTTPBearer(auto_error=False)

class SplitGroupCreate(BaseModel):
    name: str
    description: Optional[str] = None
    members: List[str]

class SplitBillCreate(BaseModel):
    group_id: str
    provider_code: str
    account_number: str
    total_amount: float
    description: Optional[str] = None
    split_type: str = "equal"
    custom_splits: Optional[dict] = None

class ContributionCreate(BaseModel):
    amount: float

async def get_current_user(credentials: HTTPAuthorizationCredentials = Depends(security)):
    if not credentials:
        raise HTTPException(status_code=401, detail="Not authenticated")
    try:
        payload = jwt.decode(credentials.credentials, JWT_SECRET, algorithms=[JWT_ALGORITHM])
        user_id = payload.get("sub")
        if not user_id:
            raise HTTPException(status_code=401, detail="Invalid token")
        user = await db.users.find_one({"id": user_id}, {"_id": 0})
        if not user:
            raise HTTPException(status_code=401, detail="User not found")
        return user
    except JWTError:
        raise HTTPException(status_code=401, detail="Invalid token")

@router.get("/groups")
async def get_my_groups(current_user: dict = Depends(get_current_user)):
    """Get all split bill groups user is part of"""
    groups = await db.split_groups.find({"members.user_id": current_user["id"]}, {"_id": 0}).to_list(100)
    return groups

@router.post("/groups")
async def create_group(group: SplitGroupCreate, current_user: dict = Depends(get_current_user)):
    """Create a new split bill group"""
    if len(group.members) < 1:
        raise HTTPException(status_code=400, detail="At least one member required")
    members = []
    not_found = []
    for phone in group.members:
        normalized_phone = phone.strip()
        if not normalized_phone.startswith("+"):
            normalized_phone = "+265" + normalized_phone.lstrip("0")
        user = await db.users.find_one({"phone": normalized_phone}, {"_id": 0, "id": 1, "full_name": 1, "phone": 1})
        if user:
            members.append({"user_id": user["id"], "full_name": user["full_name"], "phone": user["phone"], "role": "member", "joined_at": datetime.now(timezone.utc).isoformat()})
        else:
            not_found.append(phone)
    members.append({"user_id": current_user["id"], "full_name": current_user["full_name"], "phone": current_user.get("phone", ""), "role": "admin", "joined_at": datetime.now(timezone.utc).isoformat()})
    group_id = str(uuid.uuid4())
    group_doc = {"id": group_id, "name": group.name, "description": group.description, "members": members, "created_by": current_user["id"], "created_at": datetime.now(timezone.utc).isoformat(), "total_bills": 0, "total_amount": 0}
    await db.split_groups.insert_one(group_doc)
    group_doc.pop("_id", None)
    return {"success": True, "group": group_doc, "members_not_found": not_found}

@router.get("/groups/{group_id}")
async def get_group_details(group_id: str, current_user: dict = Depends(get_current_user)):
    """Get group details with bills"""
    group = await db.split_groups.find_one({"id": group_id, "members.user_id": current_user["id"]}, {"_id": 0})
    if not group:
        raise HTTPException(status_code=404, detail="Group not found")
    bills = await db.split_bills.find({"group_id": group_id}, {"_id": 0}).sort("created_at", -1).limit(20).to_list(20)
    return {**group, "bills": bills}

@router.post("/bills")
async def create_split_bill(bill: SplitBillCreate, current_user: dict = Depends(get_current_user)):
    """Create a new bill to split"""
    group = await db.split_groups.find_one({"id": bill.group_id, "members.user_id": current_user["id"]}, {"_id": 0})
    if not group:
        raise HTTPException(status_code=404, detail="Group not found")
    member_count = len(group["members"])
    splits = {}
    if bill.split_type == "equal":
        per_person = round(bill.total_amount / member_count, 2)
        for member in group["members"]:
            splits[member["user_id"]] = {"amount": per_person, "paid": 0, "status": "pending"}
    elif bill.split_type == "custom" and bill.custom_splits:
        for user_id, amount in bill.custom_splits.items():
            splits[user_id] = {"amount": amount, "paid": 0, "status": "pending"}
    else:
        raise HTTPException(status_code=400, detail="Invalid split configuration")
    bill_id = str(uuid.uuid4())
    bill_doc = {"id": bill_id, "group_id": bill.group_id, "group_name": group["name"], "provider_code": bill.provider_code, "account_number": bill.account_number, "total_amount": bill.total_amount, "description": bill.description, "split_type": bill.split_type, "splits": splits, "total_collected": 0, "status": "collecting", "created_by": current_user["id"], "created_at": datetime.now(timezone.utc).isoformat()}
    await db.split_bills.insert_one(bill_doc)
    await db.split_groups.update_one({"id": bill.group_id}, {"$inc": {"total_bills": 1, "total_amount": bill.total_amount}})
    for member in group["members"]:
        if member["user_id"] != current_user["id"]:
            await db.notifications.insert_one({"id": str(uuid.uuid4()), "user_id": member["user_id"], "title": "New Split Bill", "message": f"{current_user['full_name']} created a bill for {group['name']}: MWK {splits[member['user_id']]['amount']:,.0f}", "type": "split_bill", "data": {"bill_id": bill_id}, "read": False, "created_at": datetime.now(timezone.utc).isoformat()})
    bill_doc.pop("_id", None)
    return {"success": True, "bill": bill_doc}

@router.get("/bills/{bill_id}")
async def get_bill_details(bill_id: str, current_user: dict = Depends(get_current_user)):
    """Get bill details"""
    bill = await db.split_bills.find_one({"id": bill_id}, {"_id": 0})
    if not bill:
        raise HTTPException(status_code=404, detail="Bill not found")
    group = await db.split_groups.find_one({"id": bill["group_id"], "members.user_id": current_user["id"]}, {"_id": 0})
    if not group:
        raise HTTPException(status_code=403, detail="Not a member of this group")
    splits_with_names = {}
    for member in group["members"]:
        if member["user_id"] in bill["splits"]:
            splits_with_names[member["user_id"]] = {**bill["splits"][member["user_id"]], "full_name": member["full_name"], "phone": member["phone"]}
    return {**bill, "splits": splits_with_names, "my_share": bill["splits"].get(current_user["id"], {})}

@router.post("/bills/{bill_id}/contribute")
async def contribute_to_bill(bill_id: str, contribution: ContributionCreate, current_user: dict = Depends(get_current_user)):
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
    wallet = await db.wallets.find_one({"user_id": current_user["id"]}, {"_id": 0})
    if not wallet or wallet.get("balance", 0) < contribution.amount:
        raise HTTPException(status_code=400, detail="Insufficient wallet balance")
    await db.wallets.update_one({"user_id": current_user["id"]}, {"$inc": {"balance": -contribution.amount}})
    new_paid = user_split["paid"] + contribution.amount
    new_status = "paid" if new_paid >= user_split["amount"] else "partial"
    await db.split_bills.update_one({"id": bill_id}, {"$set": {f"splits.{current_user['id']}.paid": new_paid, f"splits.{current_user['id']}.status": new_status}, "$inc": {"total_collected": contribution.amount}})
    await db.split_contributions.insert_one({"id": str(uuid.uuid4()), "bill_id": bill_id, "user_id": current_user["id"], "amount": contribution.amount, "created_at": datetime.now(timezone.utc).isoformat()})
    updated_bill = await db.split_bills.find_one({"id": bill_id}, {"_id": 0})
    if updated_bill["total_collected"] >= updated_bill["total_amount"]:
        await db.split_bills.update_one({"id": bill_id}, {"$set": {"status": "collected"}})
    return {"success": True, "amount_paid": contribution.amount, "total_paid": new_paid, "remaining": user_split["amount"] - new_paid, "new_wallet_balance": wallet["balance"] - contribution.amount}

@router.post("/bills/{bill_id}/pay")
async def pay_split_bill(bill_id: str, current_user: dict = Depends(get_current_user)):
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
    txn_id = str(uuid.uuid4())
    reference = f"SPLIT{datetime.now().strftime('%Y%m%d%H%M%S')}{txn_id[:8].upper()}"
    fulfillment = await fulfill_utility_purchase(
        provider_code=bill["provider_code"],
        account_number=bill["account_number"],
        amount=float(bill["total_amount"]),
        reference=reference,
        customer_name=current_user.get("full_name"),
        wait_for_settlement=True,
    )
    if not fulfillment.get("success") or not fulfillment.get("token"):
        raise HTTPException(
            status_code=502,
            detail=fulfillment.get("message", "Could not issue utility token from PayChangu"),
        )
    token = fulfillment["token"]
    token_units = fulfillment.get("token_units")
    transaction = {
        "id": txn_id,
        "user_id": current_user["id"],
        "provider_code": bill["provider_code"],
        "account_number": bill["account_number"],
        "amount": bill["total_amount"],
        "fee": 0,
        "status": "success",
        "token": token,
        "token_units": token_units,
        "bill_fulfilled": True,
        "reference": reference,
        "payment_method": "split_bill",
        "split_bill_id": bill_id,
        "created_at": datetime.now(timezone.utc).isoformat(),
        "completed_at": datetime.now(timezone.utc).isoformat(),
    }
    await db.transactions.insert_one(transaction)
    await on_utility_payment_success(transaction, token_units=transaction.get("token_units"))
    await db.split_bills.update_one({"id": bill_id}, {"$set": {"status": "paid", "transaction_id": txn_id, "token": token, "paid_at": datetime.now(timezone.utc).isoformat()}})
    group = await db.split_groups.find_one({"id": bill["group_id"]}, {"_id": 0})
    for member in group["members"]:
        await db.notifications.insert_one({"id": str(uuid.uuid4()), "user_id": member["user_id"], "title": "Split Bill Paid!", "message": f"Token: {token}", "type": "payment_success", "data": {"bill_id": bill_id, "token": token}, "read": False, "created_at": datetime.now(timezone.utc).isoformat()})
    return {"success": True, "transaction_id": txn_id, "token": token, "reference": reference}

@router.get("/my-pending")
async def get_my_pending_contributions(current_user: dict = Depends(get_current_user)):
    """Get all pending bill contributions"""
    bills = await db.split_bills.find({f"splits.{current_user['id']}.status": {"$in": ["pending", "partial"]}, "status": "collecting"}, {"_id": 0}).to_list(50)
    pending = []
    for bill in bills:
        user_split = bill["splits"].get(current_user["id"], {})
        pending.append({"bill_id": bill["id"], "group_name": bill["group_name"], "provider_code": bill["provider_code"], "total_amount": bill["total_amount"], "my_share": user_split.get("amount", 0), "my_paid": user_split.get("paid", 0), "my_remaining": user_split.get("amount", 0) - user_split.get("paid", 0), "created_at": bill["created_at"]})
    return pending

def init_router(database=None, auth_dependency=None):
    return router
