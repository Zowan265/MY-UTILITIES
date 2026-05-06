"""
Insights Dashboard Routes
"""
from datetime import datetime, timezone, timedelta
from fastapi import APIRouter, Depends

from ..utils.database import db
from ..utils.auth import get_current_user

router = APIRouter(prefix="/insights", tags=["Insights"])


@router.get("/dashboard")
async def get_insights_dashboard(current_user: dict = Depends(get_current_user)):
    """Get comprehensive usage insights and recommendations"""
    meters = await db.meter_readings.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("reading_date", -1).to_list(100)
    
    transactions = await db.transactions.find({
        "user_id": current_user["id"],
        "status": "success"
    }).sort("created_at", -1).limit(50).to_list(50)
    
    total_spent = sum(t.get("amount", 0) for t in transactions)
    avg_transaction = total_spent / len(transactions) if transactions else 0
    
    by_provider = {}
    for t in transactions:
        provider = t.get("provider_code", "Unknown")
        if provider not in by_provider:
            by_provider[provider] = {"count": 0, "total": 0}
        by_provider[provider]["count"] += 1
        by_provider[provider]["total"] += t.get("amount", 0)
    
    this_month = datetime.now(timezone.utc).replace(day=1)
    last_month = (this_month - timedelta(days=1)).replace(day=1)
    
    this_month_total = sum(t.get("amount", 0) for t in transactions 
                          if datetime.fromisoformat(t.get("created_at", "").replace("Z", "+00:00")) >= this_month)
    last_month_total = sum(t.get("amount", 0) for t in transactions 
                          if last_month <= datetime.fromisoformat(t.get("created_at", "").replace("Z", "+00:00")) < this_month)
    
    if last_month_total > 0:
        change_percentage = ((this_month_total - last_month_total) / last_month_total) * 100
    else:
        change_percentage = 0
    
    tips = []
    if change_percentage > 20:
        tips.append({
            "type": "warning",
            "title": f"Spending Up {change_percentage:.0f}%",
            "description": "Your utility spending increased significantly this month. Review your usage patterns.",
            "icon": "trending_up"
        })
    elif change_percentage < -10:
        tips.append({
            "type": "success",
            "title": f"Spending Down {abs(change_percentage):.0f}%",
            "description": "Great job! Your spending decreased this month. Keep up the good habits!",
            "icon": "trending_down"
        })
    
    low_balance_meters = [m for m in meters if (m.get("balance_units", 0) or 0) < 50]
    if low_balance_meters:
        tips.append({
            "type": "alert",
            "title": f"{len(low_balance_meters)} Meter(s) Low Balance",
            "description": "Some of your meters have low balance. Consider topping up soon.",
            "icon": "warning"
        })
    
    return {
        "summary": {
            "total_spent_all_time": total_spent,
            "average_transaction": round(avg_transaction, 0),
            "transaction_count": len(transactions),
            "this_month_total": this_month_total,
            "last_month_total": last_month_total,
            "change_percentage": round(change_percentage, 1)
        },
        "by_provider": by_provider,
        "tips": tips,
        "low_balance_meters": low_balance_meters
    }


@router.get("/by-provider")
async def get_insights_by_provider(current_user: dict = Depends(get_current_user)):
    """Get detailed insights grouped by provider"""
    transactions = await db.transactions.find({
        "user_id": current_user["id"],
        "status": "success"
    }).sort("created_at", -1).to_list(200)
    
    by_provider = {}
    for t in transactions:
        provider = t.get("provider_code", "Unknown")
        if provider not in by_provider:
            by_provider[provider] = {
                "transactions": [],
                "total_spent": 0,
                "count": 0,
                "average": 0,
                "last_payment": None
            }
        
        by_provider[provider]["transactions"].append(t)
        by_provider[provider]["total_spent"] += t.get("amount", 0)
        by_provider[provider]["count"] += 1
        
        if not by_provider[provider]["last_payment"]:
            by_provider[provider]["last_payment"] = t.get("created_at")
    
    for provider in by_provider:
        if by_provider[provider]["count"] > 0:
            by_provider[provider]["average"] = by_provider[provider]["total_spent"] / by_provider[provider]["count"]
        del by_provider[provider]["transactions"]
    
    return by_provider
