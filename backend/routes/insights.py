"""
Financial Insights Routes
- Spending analytics
- Usage trends
- Predictions
- Comparisons
- Budgeting
"""
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from typing import Optional, List
from datetime import datetime, timezone, timedelta
import uuid

router = APIRouter(prefix="/insights", tags=["Financial Insights"])

# Models
class BudgetCreate(BaseModel):
    category: str  # electricity, water, tv, total
    monthly_limit: float
    alert_threshold: float = 80  # Alert when reaching this % of budget

# Dependency injection
db = None
get_current_user = None

def init_router(database, auth_dependency):
    global db, get_current_user
    db = database
    get_current_user = auth_dependency
    return router

# Helper functions
async def get_spending_by_period(user_id: str, start_date: datetime, end_date: datetime):
    """Get spending breakdown for a period"""
    pipeline = [
        {
            "$match": {
                "user_id": user_id,
                "status": "success",
                "created_at": {
                    "$gte": start_date.isoformat(),
                    "$lt": end_date.isoformat()
                }
            }
        },
        {
            "$group": {
                "_id": "$provider_code",
                "total": {"$sum": "$amount"},
                "count": {"$sum": 1},
                "avg_amount": {"$avg": "$amount"}
            }
        }
    ]
    
    results = await db.transactions.aggregate(pipeline).to_list(100)
    
    # Categorize
    categories = {
        "electricity": {"total": 0, "count": 0, "providers": []},
        "water": {"total": 0, "count": 0, "providers": []},
        "tv": {"total": 0, "count": 0, "providers": []},
        "other": {"total": 0, "count": 0, "providers": []}
    }
    
    for r in results:
        provider = r["_id"]
        if "ESCOM" in provider:
            cat = "electricity"
        elif "WATER" in provider:
            cat = "water"
        elif provider in ["DSTV", "GOTV", "STARTIMES"]:
            cat = "tv"
        else:
            cat = "other"
        
        categories[cat]["total"] += r["total"]
        categories[cat]["count"] += r["count"]
        categories[cat]["providers"].append({
            "provider": provider,
            "total": r["total"],
            "count": r["count"],
            "avg": r["avg_amount"]
        })
    
    return categories

# Routes
@router.get("/dashboard")
async def get_insights_dashboard(current_user: dict = Depends(lambda: get_current_user)):
    """Get comprehensive financial insights dashboard"""
    now = datetime.now(timezone.utc)
    
    # Current month
    start_of_month = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    
    # Last month
    if now.month == 1:
        start_of_last_month = now.replace(year=now.year - 1, month=12, day=1, hour=0, minute=0, second=0, microsecond=0)
    else:
        start_of_last_month = now.replace(month=now.month - 1, day=1, hour=0, minute=0, second=0, microsecond=0)
    
    # Get spending data
    current_month_spending = await get_spending_by_period(current_user["id"], start_of_month, now)
    last_month_spending = await get_spending_by_period(current_user["id"], start_of_last_month, start_of_month)
    
    # Calculate totals
    current_total = sum(c["total"] for c in current_month_spending.values())
    last_total = sum(c["total"] for c in last_month_spending.values())
    
    # Calculate change
    if last_total > 0:
        change_percent = ((current_total - last_total) / last_total) * 100
    else:
        change_percent = 0
    
    # Get transaction count
    tx_count = await db.transactions.count_documents({
        "user_id": current_user["id"],
        "status": "success",
        "created_at": {"$gte": start_of_month.isoformat()}
    })
    
    # Get budgets
    budgets = await db.budgets.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).to_list(10)
    
    budget_status = []
    for budget in budgets:
        if budget["category"] == "total":
            spent = current_total
        else:
            spent = current_month_spending.get(budget["category"], {}).get("total", 0)
        
        percent_used = (spent / budget["monthly_limit"] * 100) if budget["monthly_limit"] > 0 else 0
        budget_status.append({
            "category": budget["category"],
            "limit": budget["monthly_limit"],
            "spent": spent,
            "remaining": max(0, budget["monthly_limit"] - spent),
            "percent_used": round(percent_used, 1),
            "alert": percent_used >= budget["alert_threshold"]
        })
    
    return {
        "summary": {
            "current_month_total": current_total,
            "last_month_total": last_total,
            "change_percent": round(change_percent, 1),
            "change_direction": "up" if change_percent > 0 else "down" if change_percent < 0 else "same",
            "transaction_count": tx_count
        },
        "by_category": current_month_spending,
        "budgets": budget_status,
        "month": now.strftime("%B %Y")
    }

@router.get("/spending-trend")
async def get_spending_trend(
    months: int = 6,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Get spending trend over multiple months"""
    now = datetime.now(timezone.utc)
    trends = []
    
    for i in range(months):
        if now.month - i <= 0:
            month = 12 + (now.month - i)
            year = now.year - 1
        else:
            month = now.month - i
            year = now.year
        
        start = datetime(year, month, 1, tzinfo=timezone.utc)
        if month == 12:
            end = datetime(year + 1, 1, 1, tzinfo=timezone.utc)
        else:
            end = datetime(year, month + 1, 1, tzinfo=timezone.utc)
        
        # Get total for month
        pipeline = [
            {
                "$match": {
                    "user_id": current_user["id"],
                    "status": "success",
                    "created_at": {"$gte": start.isoformat(), "$lt": end.isoformat()}
                }
            },
            {
                "$group": {
                    "_id": None,
                    "total": {"$sum": "$amount"},
                    "count": {"$sum": 1}
                }
            }
        ]
        
        result = await db.transactions.aggregate(pipeline).to_list(1)
        
        trends.append({
            "month": start.strftime("%b"),
            "year": year,
            "total": result[0]["total"] if result else 0,
            "count": result[0]["count"] if result else 0
        })
    
    trends.reverse()
    
    # Calculate average
    totals = [t["total"] for t in trends if t["total"] > 0]
    avg = sum(totals) / len(totals) if totals else 0
    
    return {
        "trends": trends,
        "average_monthly": round(avg, 2),
        "highest_month": max(trends, key=lambda x: x["total"]) if trends else None,
        "lowest_month": min((t for t in trends if t["total"] > 0), key=lambda x: x["total"], default=None)
    }

@router.get("/predictions")
async def get_spending_predictions(current_user: dict = Depends(lambda: get_current_user)):
    """Get AI-powered spending predictions"""
    now = datetime.now(timezone.utc)
    
    # Get last 3 months of data
    three_months_ago = now - timedelta(days=90)
    
    pipeline = [
        {
            "$match": {
                "user_id": current_user["id"],
                "status": "success",
                "created_at": {"$gte": three_months_ago.isoformat()}
            }
        },
        {
            "$group": {
                "_id": {
                    "provider": "$provider_code",
                    "month": {"$substr": ["$created_at", 0, 7]}
                },
                "total": {"$sum": "$amount"},
                "count": {"$sum": 1}
            }
        }
    ]
    
    results = await db.transactions.aggregate(pipeline).to_list(100)
    
    # Group by provider
    provider_data = {}
    for r in results:
        provider = r["_id"]["provider"]
        if provider not in provider_data:
            provider_data[provider] = []
        provider_data[provider].append(r["total"])
    
    # Calculate predictions (simple average for now)
    predictions = []
    for provider, amounts in provider_data.items():
        avg = sum(amounts) / len(amounts)
        predictions.append({
            "provider_code": provider,
            "predicted_amount": round(avg, 2),
            "confidence": min(95, len(amounts) * 30),  # More data = higher confidence
            "trend": "stable" if len(amounts) < 2 else (
                "increasing" if amounts[-1] > amounts[0] else "decreasing"
            )
        })
    
    # Total prediction
    total_prediction = sum(p["predicted_amount"] for p in predictions)
    
    # Days remaining in month
    days_in_month = 30  # Simplified
    days_remaining = days_in_month - now.day
    
    # Current month projection
    start_of_month = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    current_spent_result = await db.transactions.aggregate([
        {
            "$match": {
                "user_id": current_user["id"],
                "status": "success",
                "created_at": {"$gte": start_of_month.isoformat()}
            }
        },
        {"$group": {"_id": None, "total": {"$sum": "$amount"}}}
    ]).to_list(1)
    
    current_spent = current_spent_result[0]["total"] if current_spent_result else 0
    daily_rate = current_spent / now.day if now.day > 0 else 0
    projected_month_end = current_spent + (daily_rate * days_remaining)
    
    return {
        "next_month_prediction": round(total_prediction, 2),
        "by_provider": predictions,
        "current_month": {
            "spent_so_far": current_spent,
            "daily_average": round(daily_rate, 2),
            "projected_total": round(projected_month_end, 2),
            "days_remaining": days_remaining
        }
    }

@router.get("/comparison")
async def get_comparison(current_user: dict = Depends(lambda: get_current_user)):
    """Compare spending with average users"""
    now = datetime.now(timezone.utc)
    start_of_month = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    
    # User's spending
    user_pipeline = [
        {
            "$match": {
                "user_id": current_user["id"],
                "status": "success",
                "created_at": {"$gte": start_of_month.isoformat()}
            }
        },
        {"$group": {"_id": None, "total": {"$sum": "$amount"}}}
    ]
    user_result = await db.transactions.aggregate(user_pipeline).to_list(1)
    user_total = user_result[0]["total"] if user_result else 0
    
    # All users average
    all_pipeline = [
        {
            "$match": {
                "status": "success",
                "created_at": {"$gte": start_of_month.isoformat()}
            }
        },
        {
            "$group": {
                "_id": "$user_id",
                "total": {"$sum": "$amount"}
            }
        },
        {
            "$group": {
                "_id": None,
                "avg": {"$avg": "$total"},
                "min": {"$min": "$total"},
                "max": {"$max": "$total"},
                "count": {"$sum": 1}
            }
        }
    ]
    all_result = await db.transactions.aggregate(all_pipeline).to_list(1)
    
    if all_result:
        avg_total = all_result[0]["avg"]
        comparison = "below" if user_total < avg_total else "above" if user_total > avg_total else "average"
        percent_diff = ((user_total - avg_total) / avg_total * 100) if avg_total > 0 else 0
    else:
        avg_total = 0
        comparison = "average"
        percent_diff = 0
    
    return {
        "your_spending": user_total,
        "average_spending": round(avg_total, 2),
        "comparison": comparison,
        "percent_difference": round(abs(percent_diff), 1),
        "users_compared": all_result[0]["count"] if all_result else 0
    }

# Routes - Budgets
@router.get("/budgets")
async def get_budgets(current_user: dict = Depends(lambda: get_current_user)):
    """Get all user budgets"""
    budgets = await db.budgets.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).to_list(10)
    
    return budgets

@router.post("/budgets")
async def create_budget(
    budget: BudgetCreate,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Create or update a budget"""
    # Check if budget exists for category
    existing = await db.budgets.find_one({
        "user_id": current_user["id"],
        "category": budget.category
    })
    
    if existing:
        # Update existing
        await db.budgets.update_one(
            {"id": existing["id"]},
            {"$set": {
                "monthly_limit": budget.monthly_limit,
                "alert_threshold": budget.alert_threshold,
                "updated_at": datetime.now(timezone.utc).isoformat()
            }}
        )
        return {"success": True, "message": "Budget updated"}
    else:
        # Create new
        budget_id = str(uuid.uuid4())
        budget_doc = {
            "id": budget_id,
            "user_id": current_user["id"],
            "category": budget.category,
            "monthly_limit": budget.monthly_limit,
            "alert_threshold": budget.alert_threshold,
            "created_at": datetime.now(timezone.utc).isoformat()
        }
        await db.budgets.insert_one(budget_doc)
        budget_doc.pop("_id", None)
        return {"success": True, "budget": budget_doc}

@router.delete("/budgets/{category}")
async def delete_budget(
    category: str,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Delete a budget"""
    result = await db.budgets.delete_one({
        "user_id": current_user["id"],
        "category": category
    })
    
    if result.deleted_count == 0:
        raise HTTPException(status_code=404, detail="Budget not found")
    
    return {"success": True}

@router.get("/tips")
async def get_saving_tips(current_user: dict = Depends(lambda: get_current_user)):
    """Get personalized saving tips based on usage"""
    now = datetime.now(timezone.utc)
    start_of_month = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    
    # Get spending by category
    spending = await get_spending_by_period(current_user["id"], start_of_month, now)
    
    tips = []
    
    # Electricity tips
    elec = spending.get("electricity", {})
    if elec.get("total", 0) > 10000:
        tips.append({
            "category": "electricity",
            "tip": "Your electricity spending is high. Consider using energy-efficient appliances and turning off lights when not in use.",
            "potential_savings": "Up to 20% reduction possible",
            "icon": "💡"
        })
    
    # Water tips
    water = spending.get("water", {})
    if water.get("total", 0) > 5000:
        tips.append({
            "category": "water",
            "tip": "Fix any leaking taps and consider collecting rainwater for gardening.",
            "potential_savings": "Up to 15% reduction possible",
            "icon": "💧"
        })
    
    # TV tips
    tv = spending.get("tv", {})
    if tv.get("count", 0) > 1:
        tips.append({
            "category": "tv",
            "tip": "You have multiple TV subscriptions. Consider consolidating to save money.",
            "potential_savings": "Save by choosing one service",
            "icon": "📺"
        })
    
    # General tips
    tips.append({
        "category": "general",
        "tip": "Set up auto-pay to never miss a payment and avoid disconnection fees.",
        "potential_savings": "Avoid late fees",
        "icon": "⏰"
    })
    
    tips.append({
        "category": "general",
        "tip": "Use the rewards program to earn points and get discounts on future payments.",
        "potential_savings": "Earn cashback on every payment",
        "icon": "🎁"
    })
    
    return tips
