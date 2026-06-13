"""
Real-Time Meter Monitoring Routes
"""
from datetime import datetime, timezone, timedelta
from typing import Optional
from fastapi import APIRouter, HTTPException, Depends

from models.schemas import MeterReading, MeterAlert
from utils.database import db
from utils.auth import get_current_user
from utils.meter_monitoring import (
    check_meter_alerts,
    _compute_daily_average,
    sync_monitoring_from_transactions,
    sync_live_meter_reading,
    sync_all_live_meters_for_user,
    enrich_meters_with_live_sync,
    compute_meter_balance_estimate,
    record_physical_check_in,
    get_check_in_live_prefill,
)

router = APIRouter(prefix="/monitoring", tags=["Monitoring"])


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
    
    daily_average = _compute_daily_average(history)
    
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


@router.post("/meters/{meter_number}/sync")
async def sync_meter_from_paychangu(
    meter_number: str,
    provider_code: str,
    force: bool = False,
    current_user: dict = Depends(get_current_user),
):
    """
    Refresh meter status from PayChangu /bills/validate.
    Cached for 15 minutes unless force=true.
    """
    result = await sync_live_meter_reading(
        current_user["id"],
        meter_number,
        provider_code,
        force=force,
    )
    if not result.get("synced") and not result.get("cached"):
        raise HTTPException(status_code=502, detail=result.get("message", "Live sync failed"))
    return {"success": True, **result}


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
async def get_monitoring_dashboard(
    sync_live: bool = True,
    current_user: dict = Depends(get_current_user),
):
    """Get comprehensive monitoring dashboard"""
    if sync_live:
        await sync_all_live_meters_for_user(current_user["id"])

    await sync_monitoring_from_transactions(current_user["id"])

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
    
    meter_list = await enrich_meters_with_live_sync(
        current_user["id"],
        list(unique_meters.values()),
    )
    total_balance = sum(m.get("effective_balance_units", 0) or 0 for m in meter_list)
    low_balance_count = len([
        m for m in meter_list
        if (m.get("balance_estimate") or {}).get("needs_recharge")
        or (m.get("effective_balance_units", 0) or 0) < 50
    ])
    live_meter_count = sum(
        1 for m in meter_list if (m.get("live_sync") or {}).get("has_live_balance")
    )
    
    return {
        "meters": meter_list,
        "alerts": alerts,
        "summary": {
            "total_meters": len(meter_list),
            "total_balance_units": total_balance,
            "low_balance_count": low_balance_count,
            "active_alerts": len(alerts),
            "live_sync_meters": live_meter_count,
        }
    }


@router.get("/meters/{meter_number}/estimate")
async def get_meter_balance_estimate(
    meter_number: str,
    provider_code: str,
    avg_daily_usage: Optional[float] = None,
    current_user: dict = Depends(get_current_user),
):
    """Live estimated prepaid balance between physical meter check-ins."""
    estimate = await compute_meter_balance_estimate(
        current_user["id"],
        meter_number,
        provider_code,
        avg_daily_usage=avg_daily_usage,
    )
    return {"success": True, "estimate": estimate}


@router.get("/meters/{meter_number}/check-in/prefill")
async def get_meter_check_in_prefill(
    meter_number: str,
    provider_code: str,
    current_user: dict = Depends(get_current_user),
):
    """Fetch PayChangu live balance to prefill the physical check-in form."""
    prefill = await get_check_in_live_prefill(
        current_user["id"],
        meter_number,
        provider_code,
    )
    return {"success": True, **prefill}


@router.post("/meters/{meter_number}/check-in")
async def physical_meter_check_in(
    meter_number: str,
    provider_code: str,
    current_balance: float,
    check_in_date: Optional[str] = None,
    use_live_balance: bool = False,
    link_live: bool = True,
    current_user: dict = Depends(get_current_user),
):
    """
    Record a verified on-meter balance (physical check-in).
    Resets the estimation baseline and links with PayChangu live data when available.
    """
    if current_balance < 0:
        raise HTTPException(status_code=400, detail="Balance cannot be negative")

    try:
        result = await record_physical_check_in(
            current_user["id"],
            meter_number,
            provider_code,
            current_balance,
            check_in_date=check_in_date,
            use_live_balance=use_live_balance,
            link_live=link_live,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc

    return {"success": True, **result}
