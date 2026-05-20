"""
Admin Routes
"""
from datetime import datetime, timezone, timedelta
from typing import Optional
from fastapi import APIRouter, HTTPException, Depends

from utils.database import db
from utils.auth import get_admin_user, generate_token

router = APIRouter(prefix="/admin", tags=["Admin"])


@router.get("/analytics")
async def get_admin_analytics(admin_user: dict = Depends(get_admin_user)):
    """Get admin analytics dashboard data"""
    
    total_users = await db.users.count_documents({})
    admin_users = await db.users.count_documents({"is_admin": True})
    
    thirty_days_ago = (datetime.now(timezone.utc) - timedelta(days=30)).isoformat()
    new_users_30d = await db.users.count_documents({"created_at": {"$gte": thirty_days_ago}})
    
    total_transactions = await db.transactions.count_documents({})
    successful_transactions = await db.transactions.count_documents({"status": "success"})
    pending_transactions = await db.transactions.count_documents({"status": "pending"})
    failed_transactions = await db.transactions.count_documents({"status": "failed"})
    
    revenue_pipeline = [
        {"$match": {"status": "success"}},
        {"$group": {"_id": None, "total": {"$sum": "$amount"}}}
    ]
    revenue_result = await db.transactions.aggregate(revenue_pipeline).to_list(1)
    total_revenue = revenue_result[0]["total"] if revenue_result else 0
    
    service_pipeline = [
        {"$match": {"status": "success"}},
        {"$group": {
            "_id": "$provider_code",
            "count": {"$sum": 1},
            "revenue": {"$sum": "$amount"}
        }},
        {"$sort": {"count": -1}}
    ]
    service_stats = await db.transactions.aggregate(service_pipeline).to_list(100)
    
    recent_transactions = await db.transactions.find(
        {}, {"_id": 0}
    ).sort("created_at", -1).limit(10).to_list(10)
    
    recent_users = await db.users.find(
        {}, {"_id": 0}
    ).sort("created_at", -1).limit(10).to_list(10)
    
    daily_stats = []
    for i in range(7):
        day_start = datetime.now(timezone.utc).replace(hour=0, minute=0, second=0, microsecond=0) - timedelta(days=i)
        day_end = day_start + timedelta(days=1)
        
        day_pipeline = [
            {"$match": {
                "created_at": {"$gte": day_start.isoformat(), "$lt": day_end.isoformat()},
                "status": "success"
            }},
            {"$group": {"_id": None, "count": {"$sum": 1}, "revenue": {"$sum": "$amount"}}}
        ]
        day_result = await db.transactions.aggregate(day_pipeline).to_list(1)
        
        daily_stats.append({
            "date": day_start.strftime("%Y-%m-%d"),
            "day": day_start.strftime("%a"),
            "transactions": day_result[0]["count"] if day_result else 0,
            "revenue": day_result[0]["revenue"] if day_result else 0
        })
    
    daily_stats.reverse()
    
    return {
        "users": {
            "total": total_users,
            "admins": admin_users,
            "new_last_30_days": new_users_30d
        },
        "transactions": {
            "total": total_transactions,
            "successful": successful_transactions,
            "pending": pending_transactions,
            "failed": failed_transactions
        },
        "revenue": {
            "total": total_revenue,
            "currency": "MWK"
        },
        "service_breakdown": service_stats,
        "daily_stats": daily_stats,
        "recent_transactions": recent_transactions,
        "recent_users": recent_users
    }


@router.get("/users")
async def get_all_users(
    skip: int = 0,
    limit: int = 50,
    admin_user: dict = Depends(get_admin_user)
):
    """Get all users (admin only)"""
    users = await db.users.find({}, {"_id": 0}).skip(skip).limit(limit).sort("created_at", -1).to_list(limit)
    total = await db.users.count_documents({})
    return {"users": users, "total": total, "skip": skip, "limit": limit}


@router.get("/transactions")
async def get_all_transactions(
    skip: int = 0,
    limit: int = 50,
    status: Optional[str] = None,
    provider: Optional[str] = None,
    admin_user: dict = Depends(get_admin_user)
):
    """Get all transactions (admin only)"""
    query = {}
    if status:
        query["status"] = status
    if provider:
        query["provider_code"] = provider
    
    transactions = await db.transactions.find(query, {"_id": 0}).skip(skip).limit(limit).sort("created_at", -1).to_list(limit)
    total = await db.transactions.count_documents(query)
    return {"transactions": transactions, "total": total, "skip": skip, "limit": limit}


@router.put("/users/{user_id}/toggle-admin")
async def toggle_user_admin(
    user_id: str,
    admin_user: dict = Depends(get_admin_user)
):
    """Toggle admin status for a user"""
    user = await db.users.find_one({"id": user_id}, {"_id": 0})
    if not user:
        raise HTTPException(status_code=404, detail="User not found")
    
    new_admin_status = not user.get("is_admin", False)
    await db.users.update_one({"id": user_id}, {"$set": {"is_admin": new_admin_status}})
    
    return {"success": True, "user_id": user_id, "is_admin": new_admin_status}


async def _complete_transaction_record(tx: dict) -> dict:
    """Mark a pending transaction successful and attach a utility token."""
    if tx.get("status") not in ("pending", "processing"):
        raise HTTPException(
            status_code=400,
            detail=f"Transaction is already {tx.get('status')}",
        )

    token = generate_token()
    token_units = round(tx["amount"] / 50, 2)
    update_data = {
        "status": "success",
        "token": token,
        "token_units": token_units,
        "completed_at": datetime.now(timezone.utc).isoformat(),
    }

    provider = await db.providers.find_one({"code": tx["provider_code"]}, {"_id": 0})
    if provider and provider.get("type") == "tv":
        update_data["expires_at"] = (
            datetime.now(timezone.utc) + timedelta(days=30)
        ).isoformat()

    await db.transactions.update_one({"id": tx["id"]}, {"$set": update_data})
    updated = await db.transactions.find_one({"id": tx["id"]}, {"_id": 0})
    return updated or {**tx, **update_data}


@router.post("/transactions/{transaction_id}/complete")
async def complete_transaction(
    transaction_id: str,
    admin_user: dict = Depends(get_admin_user),
):
    """Complete a single pending transaction (admin only)."""
    tx = await db.transactions.find_one({"id": transaction_id}, {"_id": 0})
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")

    updated = await _complete_transaction_record(tx)
    return {
        "success": True,
        "transaction_id": transaction_id,
        "token": updated.get("token"),
        "status": updated.get("status"),
    }


@router.post("/transactions/complete-all-pending")
async def complete_all_pending_transactions(
    admin_user: dict = Depends(get_admin_user),
):
    """Complete all pending transactions (admin only)."""
    pending = await db.transactions.find(
        {"status": "pending"}, {"_id": 0}
    ).to_list(500)

    completed = []
    errors = []
    for tx in pending:
        try:
            updated = await _complete_transaction_record(tx)
            completed.append(
                {
                    "transaction_id": tx["id"],
                    "reference": tx.get("reference"),
                    "token": updated.get("token"),
                }
            )
        except HTTPException as exc:
            errors.append(
                {"transaction_id": tx["id"], "error": exc.detail}
            )

    return {
        "success": True,
        "completed": completed,
        "completed_count": len(completed),
        "errors": errors,
    }
