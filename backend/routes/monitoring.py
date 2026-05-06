"""
Real-Time Meter Monitoring Routes
"""
import uuid
from datetime import datetime, timezone, timedelta
from typing import Optional
from fastapi import APIRouter, HTTPException, Depends

from ..models.schemas import MeterReading, MeterAlert
from ..utils.database import db
from ..utils.auth import get_current_user

router = APIRouter(prefix="/monitoring", tags=["Monitoring"])


async def check_meter_alerts(user_id: str, meter_number: str, balance_units: float, daily_average: float):
    """Check and trigger alerts for a meter"""
    alerts = await db.meter_alerts.find({
        "user_id": user_id,
        "meter_number": meter_number,
        "is_active": True
    }).to_list(10)
    
    for alert in alerts:
        triggered = False
        message = ""
        
        if alert["alert_type"] == "low_balance" and balance_units:
            if balance_units < alert["threshold"]:
                triggered = True
                message = f"Low balance alert: {balance_units:.1f} units remaining"
        
        elif alert["alert_type"] == "high_usage" and daily_average:
            if daily_average > alert["threshold"]:
                triggered = True
                message = f"High usage alert: {daily_average:.1f} units/day"
        
        if triggered:
            # Create notification
            notification = {
                "id": str(uuid.uuid4()),
                "user_id": user_id,
                "title": f"Meter Alert - {meter_number}",
                "message": message,
                "type": "meter_alert",
                "data": {"meter_number": meter_number, "alert_type": alert["alert_type"]},
                "is_read": False,
                "created_at": datetime.now(timezone.utc).isoformat()
            }
            await db.notifications.insert_one(notification)
            
            # Update alert last triggered
            await db.meter_alerts.update_one(
                {"id": alert["id"]},
                {"$set": {"last_triggered": datetime.now(timezone.utc).isoformat()}}
            )


@router.get("/meters")
async def get_monitored_meters(current_user: dict = Depends(get_current_user)):
    """Get all meters being monitored by the user"""
    meters = await db.meter_readings.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("reading_date", -1).to_list(100)
    
    unique_meters = {}
    for meter in meters:
        key = f"{meter['meter_number']}_{meter['provider_code']}"
        if key not in unique_meters:
            unique_meters[key] = meter
    
    return list(unique_meters.values())


@router.post("/meters/add")
async def add_meter_for_monitoring(
    meter_number: str,
    provider_code: str,
    current_user: dict = Depends(get_current_user)
):
    """Add a meter for real-time monitoring"""
    existing = await db.meter_readings.find_one({
        "user_id": current_user["id"],
        "meter_number": meter_number,
        "provider_code": provider_code
    })
    
    if existing:
        return {"success": True, "message": "Meter already being monitored"}
    
    reading = MeterReading(
        user_id=current_user["id"],
        meter_number=meter_number,
        provider_code=provider_code,
        reading_type="electricity" if "escom" in provider_code.lower() else "water",
        current_reading=0,
        balance_units=0,
        balance_amount=0
    )
    
    await db.meter_readings.insert_one(reading.model_dump())
    
    return {"success": True, "message": "Meter added for monitoring", "meter": reading.model_dump()}


@router.post("/meters/{meter_number}/reading")
async def update_meter_reading(
    meter_number: str,
    provider_code: str,
    current_reading: float,
    balance_units: Optional[float] = None,
    balance_amount: Optional[float] = None,
    current_user: dict = Depends(get_current_user)
):
    """Update meter reading manually or via API"""
    previous = await db.meter_readings.find_one(
        {"user_id": current_user["id"], "meter_number": meter_number, "provider_code": provider_code},
        {"_id": 0},
        sort=[("reading_date", -1)]
    )
    
    previous_reading = previous["current_reading"] if previous else 0
    units_used = current_reading - previous_reading if previous_reading > 0 else 0
    
    week_ago = (datetime.now(timezone.utc) - timedelta(days=7)).isoformat()
    history = await db.meter_readings.find({
        "user_id": current_user["id"],
        "meter_number": meter_number,
        "reading_date": {"$gte": week_ago}
    }).to_list(100)
    
    daily_average = 0
    if len(history) > 1:
        total_units = sum(r.get("units_used", 0) for r in history if r.get("units_used"))
        days = max(1, len(history))
        daily_average = total_units / days
    
    estimated_days = None
    if balance_units and daily_average > 0:
        estimated_days = int(balance_units / daily_average)
    
    reading = MeterReading(
        user_id=current_user["id"],
        meter_number=meter_number,
        provider_code=provider_code,
        reading_type="electricity" if "escom" in provider_code.lower() else "water",
        current_reading=current_reading,
        previous_reading=previous_reading,
        units_used=units_used,
        balance_units=balance_units,
        balance_amount=balance_amount,
        daily_average=round(daily_average, 2),
        estimated_days_remaining=estimated_days
    )
    
    await db.meter_readings.insert_one(reading.model_dump())
    await check_meter_alerts(current_user["id"], meter_number, balance_units or 0, daily_average)
    
    return {"success": True, "reading": reading.model_dump()}


@router.get("/meters/{meter_number}/history")
async def get_meter_history(
    meter_number: str,
    provider_code: str,
    period: str = "week",
    current_user: dict = Depends(get_current_user)
):
    """Get meter usage history"""
    if period == "week":
        start_date = datetime.now(timezone.utc) - timedelta(days=7)
    elif period == "month":
        start_date = datetime.now(timezone.utc) - timedelta(days=30)
    else:
        start_date = datetime.now(timezone.utc) - timedelta(days=365)
    
    readings = await db.meter_readings.find({
        "user_id": current_user["id"],
        "meter_number": meter_number,
        "provider_code": provider_code,
        "reading_date": {"$gte": start_date.isoformat()}
    }, {"_id": 0}).sort("reading_date", 1).to_list(1000)
    
    return {"history": readings, "period": period}


@router.post("/alerts")
async def create_meter_alert(
    meter_number: str,
    alert_type: str,
    threshold: float,
    current_user: dict = Depends(get_current_user)
):
    """Create a meter alert"""
    alert = MeterAlert(
        user_id=current_user["id"],
        meter_number=meter_number,
        alert_type=alert_type,
        threshold=threshold
    )
    
    await db.meter_alerts.insert_one(alert.model_dump())
    return {"success": True, "alert": alert.model_dump()}


@router.get("/alerts")
async def get_meter_alerts(current_user: dict = Depends(get_current_user)):
    """Get all meter alerts for user"""
    alerts = await db.meter_alerts.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).to_list(100)
    return alerts


@router.get("/dashboard")
async def get_monitoring_dashboard(current_user: dict = Depends(get_current_user)):
    """Get comprehensive monitoring dashboard"""
    meters = await db.meter_readings.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("reading_date", -1).to_list(100)
    
    unique_meters = {}
    for meter in meters:
        key = f"{meter['meter_number']}_{meter['provider_code']}"
        if key not in unique_meters:
            unique_meters[key] = meter
    
    alerts = await db.meter_alerts.find(
        {"user_id": current_user["id"], "is_active": True},
        {"_id": 0}
    ).to_list(50)
    
    meter_list = list(unique_meters.values())
    total_balance = sum(m.get("balance_units", 0) or 0 for m in meter_list)
    low_balance_count = len([m for m in meter_list if (m.get("balance_units", 0) or 0) < 50])
    
    return {
        "meters": meter_list,
        "alerts": alerts,
        "summary": {
            "total_meters": len(meter_list),
            "total_balance_units": total_balance,
            "low_balance_count": low_balance_count,
            "active_alerts": len(alerts)
        }
    }
