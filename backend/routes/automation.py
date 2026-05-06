"""
Smart Automation Routes (Auto-Pay, Predictions, Reminders)
"""
from datetime import datetime, timezone, timedelta
from typing import Optional, List
from fastapi import APIRouter, HTTPException, Depends

from ..models.schemas import AutoPayRule
from ..utils.database import db
from ..utils.auth import get_current_user

router = APIRouter(prefix="/automation", tags=["Automation"])


def _get_saving_tips(trend: str, avg_amount: float) -> List[dict]:
    """Get personalized saving tips based on usage trend"""
    tips = []
    
    if trend == "increasing":
        tips = [
            {"title": "Check for leaks", "description": "Increasing usage may indicate water leaks or faulty appliances", "savings": avg_amount * 0.1},
            {"title": "Off-peak usage", "description": "Use high-power appliances during off-peak hours", "savings": avg_amount * 0.05},
            {"title": "Energy audit", "description": "Consider a professional energy audit to identify waste", "savings": avg_amount * 0.15}
        ]
    elif trend == "stable":
        tips = [
            {"title": "LED lighting", "description": "Switch to LED bulbs to reduce electricity by 75%", "savings": avg_amount * 0.05},
            {"title": "Smart power strips", "description": "Eliminate phantom power drain with smart strips", "savings": avg_amount * 0.03}
        ]
    else:
        tips = [
            {"title": "Keep it up!", "description": "Your usage is decreasing - great job!", "savings": 0},
            {"title": "Share your tips", "description": "Help others by sharing what works for you", "savings": 0}
        ]
    
    return tips


@router.post("/auto-pay-rules")
async def create_auto_pay_rule(
    meter_number: str,
    provider_code: str,
    rule_name: str,
    trigger_type: str,
    payment_amount: float,
    balance_threshold: Optional[float] = None,
    schedule_day: Optional[int] = None,
    max_monthly_spend: Optional[float] = None,
    current_user: dict = Depends(get_current_user)
):
    """Create an auto-pay rule for a meter"""
    rule = AutoPayRule(
        user_id=current_user["id"],
        meter_number=meter_number,
        provider_code=provider_code,
        rule_name=rule_name,
        trigger_type=trigger_type,
        payment_amount=payment_amount,
        balance_threshold=balance_threshold,
        schedule_day=schedule_day,
        max_monthly_spend=max_monthly_spend
    )
    
    await db.auto_pay_rules.insert_one(rule.model_dump())
    return {"success": True, "rule": rule.model_dump()}


@router.get("/auto-pay-rules")
async def get_auto_pay_rules(current_user: dict = Depends(get_current_user)):
    """Get all auto-pay rules for user"""
    rules = await db.auto_pay_rules.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).to_list(100)
    return rules


@router.put("/auto-pay-rules/{rule_id}/toggle")
async def toggle_auto_pay_rule(rule_id: str, current_user: dict = Depends(get_current_user)):
    """Enable/disable an auto-pay rule"""
    rule = await db.auto_pay_rules.find_one({"id": rule_id, "user_id": current_user["id"]})
    if not rule:
        raise HTTPException(status_code=404, detail="Rule not found")
    
    new_status = not rule.get("is_active", True)
    await db.auto_pay_rules.update_one(
        {"id": rule_id},
        {"$set": {"is_active": new_status}}
    )
    
    return {"success": True, "is_active": new_status}


@router.delete("/auto-pay-rules/{rule_id}")
async def delete_auto_pay_rule(rule_id: str, current_user: dict = Depends(get_current_user)):
    """Delete an auto-pay rule"""
    result = await db.auto_pay_rules.delete_one({"id": rule_id, "user_id": current_user["id"]})
    if result.deleted_count == 0:
        raise HTTPException(status_code=404, detail="Rule not found")
    return {"success": True}


@router.get("/predictions/{meter_number}")
async def get_bill_prediction(
    meter_number: str,
    provider_code: str,
    current_user: dict = Depends(get_current_user)
):
    """Get AI-powered bill prediction based on usage patterns"""
    transactions = await db.transactions.find({
        "user_id": current_user["id"],
        "account_number": meter_number,
        "status": "success"
    }).sort("created_at", -1).limit(12).to_list(12)
    
    readings = await db.meter_readings.find({
        "user_id": current_user["id"],
        "meter_number": meter_number
    }).sort("reading_date", -1).limit(30).to_list(30)
    
    if not transactions and not readings:
        return {
            "has_prediction": False,
            "message": "Not enough data for prediction. Make a few payments first."
        }
    
    amounts = [t["amount"] for t in transactions if t.get("amount")]
    avg_amount = sum(amounts) / len(amounts) if amounts else 0
    
    if len(amounts) >= 3:
        recent_avg = sum(amounts[:3]) / 3
        older_avg = sum(amounts[3:6]) / 3 if len(amounts) >= 6 else recent_avg
        trend = "increasing" if recent_avg > older_avg * 1.1 else "decreasing" if recent_avg < older_avg * 0.9 else "stable"
    else:
        trend = "stable"
    
    if trend == "increasing":
        predicted = avg_amount * 1.15
        factors = ["Usage trend is increasing", "Consider checking for energy leaks"]
    elif trend == "decreasing":
        predicted = avg_amount * 0.9
        factors = ["Great job! Your usage is decreasing", "Keep up the good habits"]
    else:
        predicted = avg_amount
        factors = ["Usage is stable", "No significant changes detected"]
    
    month = datetime.now().month
    if month in [6, 7, 8]:
        predicted *= 1.1
        factors.append("Seasonal increase expected (winter)")
    elif month in [11, 12, 1, 2]:
        predicted *= 1.05
        factors.append("Slight increase expected (summer cooling)")
    
    confidence = min(0.95, 0.5 + (len(transactions) * 0.05))
    
    return {
        "has_prediction": True,
        "predicted_amount": round(predicted, 0),
        "predicted_units": round(predicted / 50, 1),
        "confidence": round(confidence, 2),
        "trend": trend,
        "factors": factors,
        "saving_tips": _get_saving_tips(trend, avg_amount),
        "historical_average": round(avg_amount, 0),
        "data_points": len(transactions)
    }


@router.get("/reminders")
async def get_smart_reminders(current_user: dict = Depends(get_current_user)):
    """Get smart reminders for the user"""
    reminders = await db.smart_reminders.find(
        {"user_id": current_user["id"], "is_read": False},
        {"_id": 0}
    ).sort("created_at", -1).limit(20).to_list(20)
    return reminders


@router.put("/reminders/{reminder_id}/read")
async def mark_reminder_read(reminder_id: str, current_user: dict = Depends(get_current_user)):
    """Mark a reminder as read"""
    await db.smart_reminders.update_one(
        {"id": reminder_id, "user_id": current_user["id"]},
        {"$set": {"is_read": True}}
    )
    return {"success": True}
