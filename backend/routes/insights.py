"""
Financial Insights Routes - Spending analytics and budgeting
"""
from fastapi import APIRouter, HTTPException, Depends
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from pydantic import BaseModel
from typing import Optional
from datetime import datetime, timezone, timedelta
import uuid
import os
from motor.motor_asyncio import AsyncIOMotorClient
from jose import jwt, JWTError

router = APIRouter(prefix="/insights", tags=["Financial Insights"])

mongo_url = os.environ.get('MONGO_URL', 'mongodb://localhost:27017')
client = AsyncIOMotorClient(mongo_url)
db = client[os.environ.get('DB_NAME', 'test_database')]

JWT_SECRET = os.environ.get('JWT_SECRET', 'myutilities_secret_key_2024')
JWT_ALGORITHM = "HS256"
security = HTTPBearer(auto_error=False)

class BudgetCreate(BaseModel):
    category: str
    monthly_limit: float
    alert_threshold: float = 80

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

async def get_spending_by_period(user_id: str, start_date: datetime, end_date: datetime):
    """Get spending breakdown for a period"""
    pipeline = [{"$match": {"user_id": user_id, "status": "success", "created_at": {"$gte": start_date.isoformat(), "$lt": end_date.isoformat()}}}, {"$group": {"_id": "$provider_code", "total": {"$sum": "$amount"}, "count": {"$sum": 1}, "avg_amount": {"$avg": "$amount"}, "fees": {"$sum": {"$ifNull": ["$fee", 0]}}}}]
    results = await db.transactions.aggregate(pipeline).to_list(100)
    categories = {"electricity": {"total": 0, "count": 0, "fees": 0, "providers": []}, "water": {"total": 0, "count": 0, "fees": 0, "providers": []}, "tv": {"total": 0, "count": 0, "fees": 0, "providers": []}, "other": {"total": 0, "count": 0, "fees": 0, "providers": []}}
    for r in results:
        provider = r["_id"] or "UNKNOWN"
        if "ESCOM" in provider:
            cat = "electricity"
        elif "WATER" in provider or "WB" in provider or "LWB" in provider or "BWB" in provider:
            cat = "water"
        elif provider in ["DSTV", "GOTV", "STARTIMES"]:
            cat = "tv"
        else:
            cat = "other"
        categories[cat]["total"] += r["total"]
        categories[cat]["count"] += r["count"]
        categories[cat]["fees"] += r.get("fees", 0)
        categories[cat]["providers"].append({"provider": provider, "total": r["total"], "count": r["count"], "avg": r["avg_amount"]})
    return categories

@router.get("/dashboard")
async def get_insights_dashboard(current_user: dict = Depends(get_current_user)):
    """Get comprehensive financial insights dashboard"""
    now = datetime.now(timezone.utc)
    start_of_month = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    if now.month == 1:
        start_of_last_month = now.replace(year=now.year - 1, month=12, day=1, hour=0, minute=0, second=0, microsecond=0)
    else:
        start_of_last_month = now.replace(month=now.month - 1, day=1, hour=0, minute=0, second=0, microsecond=0)
    current_month_spending = await get_spending_by_period(current_user["id"], start_of_month, now)
    last_month_spending = await get_spending_by_period(current_user["id"], start_of_last_month, start_of_month)
    current_total = sum(c["total"] for c in current_month_spending.values())
    current_fees = sum(c["fees"] for c in current_month_spending.values())
    last_total = sum(c["total"] for c in last_month_spending.values())
    change_percent = ((current_total - last_total) / last_total) * 100 if last_total > 0 else 0
    tx_count = await db.transactions.count_documents({"user_id": current_user["id"], "status": "success", "created_at": {"$gte": start_of_month.isoformat()}})
    budgets = await db.budgets.find({"user_id": current_user["id"]}, {"_id": 0}).to_list(10)
    budget_status = []
    for budget in budgets:
        spent = current_total if budget["category"] == "total" else current_month_spending.get(budget["category"], {}).get("total", 0)
        percent_used = (spent / budget["monthly_limit"] * 100) if budget["monthly_limit"] > 0 else 0
        budget_status.append({"category": budget["category"], "limit": budget["monthly_limit"], "spent": spent, "remaining": max(0, budget["monthly_limit"] - spent), "percent_used": round(percent_used, 1), "alert": percent_used >= budget["alert_threshold"]})
    return {"summary": {"current_month_total": current_total, "current_month_fees": current_fees, "last_month_total": last_total, "change_percent": round(change_percent, 1), "change_direction": "up" if change_percent > 0 else "down" if change_percent < 0 else "same", "transaction_count": tx_count, "platform_fee_percent": 4.0}, "by_category": current_month_spending, "budgets": budget_status, "month": now.strftime("%B %Y")}

@router.get("/spending-trend")
async def get_spending_trend(months: int = 6, current_user: dict = Depends(get_current_user)):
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
        end = datetime(year + 1, 1, 1, tzinfo=timezone.utc) if month == 12 else datetime(year, month + 1, 1, tzinfo=timezone.utc)
        pipeline = [{"$match": {"user_id": current_user["id"], "status": "success", "created_at": {"$gte": start.isoformat(), "$lt": end.isoformat()}}}, {"$group": {"_id": None, "total": {"$sum": "$amount"}, "count": {"$sum": 1}, "fees": {"$sum": {"$ifNull": ["$fee", 0]}}}}]
        result = await db.transactions.aggregate(pipeline).to_list(1)
        trends.append({"month": start.strftime("%b"), "year": year, "total": result[0]["total"] if result else 0, "count": result[0]["count"] if result else 0, "fees": result[0].get("fees", 0) if result else 0})
    trends.reverse()
    totals = [t["total"] for t in trends if t["total"] > 0]
    avg = sum(totals) / len(totals) if totals else 0
    return {"trends": trends, "average_monthly": round(avg, 2), "highest_month": max(trends, key=lambda x: x["total"]) if trends else None, "lowest_month": min((t for t in trends if t["total"] > 0), key=lambda x: x["total"], default=None)}

@router.get("/predictions")
async def get_spending_predictions(current_user: dict = Depends(get_current_user)):
    """Get spending predictions based on history"""
    now = datetime.now(timezone.utc)
    three_months_ago = now - timedelta(days=90)
    pipeline = [{"$match": {"user_id": current_user["id"], "status": "success", "created_at": {"$gte": three_months_ago.isoformat()}}}, {"$group": {"_id": {"provider": "$provider_code", "month": {"$substr": ["$created_at", 0, 7]}}, "total": {"$sum": "$amount"}, "count": {"$sum": 1}}}]
    results = await db.transactions.aggregate(pipeline).to_list(100)
    provider_data = {}
    for r in results:
        provider = r["_id"]["provider"]
        if provider not in provider_data:
            provider_data[provider] = []
        provider_data[provider].append(r["total"])
    predictions = []
    for provider, amounts in provider_data.items():
        avg = sum(amounts) / len(amounts)
        predictions.append({"provider_code": provider, "predicted_amount": round(avg, 2), "confidence": min(95, len(amounts) * 30), "trend": "stable" if len(amounts) < 2 else ("increasing" if amounts[-1] > amounts[0] else "decreasing")})
    total_prediction = sum(p["predicted_amount"] for p in predictions)
    days_remaining = 30 - now.day
    start_of_month = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    current_spent_result = await db.transactions.aggregate([{"$match": {"user_id": current_user["id"], "status": "success", "created_at": {"$gte": start_of_month.isoformat()}}}, {"$group": {"_id": None, "total": {"$sum": "$amount"}}}]).to_list(1)
    current_spent = current_spent_result[0]["total"] if current_spent_result else 0
    daily_rate = current_spent / now.day if now.day > 0 else 0
    projected_month_end = current_spent + (daily_rate * days_remaining)
    return {"next_month_prediction": round(total_prediction, 2), "by_provider": predictions, "current_month": {"spent_so_far": current_spent, "daily_average": round(daily_rate, 2), "projected_total": round(projected_month_end, 2), "days_remaining": days_remaining}}

@router.get("/budgets")
async def get_budgets(current_user: dict = Depends(get_current_user)):
    """Get all user budgets"""
    budgets = await db.budgets.find({"user_id": current_user["id"]}, {"_id": 0}).to_list(10)
    return budgets

@router.post("/budgets")
async def create_budget(budget: BudgetCreate, current_user: dict = Depends(get_current_user)):
    """Create or update a budget"""
    existing = await db.budgets.find_one({"user_id": current_user["id"], "category": budget.category})
    if existing:
        await db.budgets.update_one({"id": existing["id"]}, {"$set": {"monthly_limit": budget.monthly_limit, "alert_threshold": budget.alert_threshold, "updated_at": datetime.now(timezone.utc).isoformat()}})
        return {"success": True, "message": "Budget updated"}
    budget_id = str(uuid.uuid4())
    budget_doc = {"id": budget_id, "user_id": current_user["id"], "category": budget.category, "monthly_limit": budget.monthly_limit, "alert_threshold": budget.alert_threshold, "created_at": datetime.now(timezone.utc).isoformat()}
    await db.budgets.insert_one(budget_doc)
    budget_doc.pop("_id", None)
    return {"success": True, "budget": budget_doc}

@router.delete("/budgets/{category}")
async def delete_budget(category: str, current_user: dict = Depends(get_current_user)):
    """Delete a budget"""
    result = await db.budgets.delete_one({"user_id": current_user["id"], "category": category})
    if result.deleted_count == 0:
        raise HTTPException(status_code=404, detail="Budget not found")
    return {"success": True}

@router.get("/tips")
async def get_saving_tips(current_user: dict = Depends(get_current_user)):
    """Get personalized saving tips"""
    now = datetime.now(timezone.utc)
    start_of_month = now.replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    spending = await get_spending_by_period(current_user["id"], start_of_month, now)
    tips = []
    if spending.get("electricity", {}).get("total", 0) > 10000:
        tips.append({"category": "electricity", "tip": "Your electricity spending is high. Consider using energy-efficient appliances.", "potential_savings": "Up to 20% reduction", "icon": "💡"})
    if spending.get("water", {}).get("total", 0) > 5000:
        tips.append({"category": "water", "tip": "Fix any leaking taps and collect rainwater for gardening.", "potential_savings": "Up to 15% reduction", "icon": "💧"})
    if spending.get("tv", {}).get("count", 0) > 1:
        tips.append({"category": "tv", "tip": "You have multiple TV subscriptions. Consider consolidating.", "potential_savings": "Save by choosing one", "icon": "📺"})
    tips.append({"category": "general", "tip": "Pay from your wallet for faster repeat purchases on saved meters.", "potential_savings": "Save time", "icon": "⚡"})
    tips.append({"category": "general", "tip": "Set up scheduled payments to never miss a due date.", "potential_savings": "Avoid late fees", "icon": "⏰"})
    return tips

def init_router(database=None, auth_dependency=None):
    return router
