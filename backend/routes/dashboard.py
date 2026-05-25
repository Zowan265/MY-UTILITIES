"""
Dashboard Routes
"""
from datetime import datetime, timezone, timedelta
from fastapi import APIRouter, Depends

from utils.database import db
from utils.auth import get_current_user
from utils.transaction_crypto import decrypt_transactions_list

router = APIRouter(tags=["Dashboard"])


@router.get("/dashboard/stats")
async def get_dashboard_stats(current_user: dict = Depends(get_current_user)):
    """Get dashboard statistics"""
    pipeline = [
        {"$match": {"user_id": current_user["id"], "status": "success"}},
        {"$group": {"_id": None, "total": {"$sum": "$amount"}, "count": {"$sum": 1}}}
    ]
    
    result = await db.transactions.aggregate(pipeline).to_list(1)
    total_spent = result[0]["total"] if result else 0
    total_tokens = result[0]["count"] if result else 0
    
    recent = await db.transactions.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("created_at", -1).limit(5).to_list(5)
    
    accounts_count = await db.saved_accounts.count_documents({"user_id": current_user["id"]})
    
    now = datetime.now(timezone.utc)
    future_date = now + timedelta(days=7)
    
    expiring_txs = await db.transactions.find({
        "user_id": current_user["id"],
        "status": "success",
        "expires_at": {"$ne": None},
        "provider_code": {"$in": ["DSTV", "GOTV"]}
    }, {"_id": 0}).to_list(100)
    
    expiring_soon = []
    for tx in expiring_txs:
        if tx.get("expires_at"):
            try:
                expiry = datetime.fromisoformat(tx["expires_at"].replace("Z", "+00:00"))
                if now <= expiry <= future_date:
                    days_left = (expiry - now).days
                    expiring_soon.append({
                        "id": tx["id"],
                        "provider_code": tx["provider_code"],
                        "account_number": tx["account_number"],
                        "package_name": tx.get("package_name"),
                        "expires_at": tx["expires_at"],
                        "days_left": days_left
                    })
            except Exception:
                pass
    
    return {
        "total_spent": total_spent,
        "total_tokens": total_tokens,
        "saved_accounts": accounts_count,
        "recent_transactions": decrypt_transactions_list(recent),
        "expiring_subscriptions": expiring_soon
    }
