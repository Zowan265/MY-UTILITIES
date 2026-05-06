"""
Security & Fraud Protection Routes
"""
import uuid
from datetime import datetime, timezone, timedelta
from typing import Optional
from fastapi import APIRouter, HTTPException, Depends

from ..models.schemas import TrustedBeneficiary, FraudAlert, UserSecuritySettings
from ..utils.database import db
from ..utils.auth import get_current_user

router = APIRouter(prefix="/security", tags=["Security"])


async def check_fraud_indicators(user_id: str, transaction: dict) -> Optional[FraudAlert]:
    """Check transaction for fraud indicators"""
    alerts = []
    
    # Get user's transaction history
    recent_txs = await db.transactions.find({
        "user_id": user_id,
        "created_at": {"$gte": (datetime.now(timezone.utc) - timedelta(hours=24)).isoformat()}
    }).to_list(100)
    
    # Get security settings
    settings = await db.security_settings.find_one({"user_id": user_id})
    if not settings:
        settings = UserSecuritySettings(user_id=user_id).model_dump()
    
    amount = transaction.get("amount", 0)
    
    # Check for unusual amount
    if amount > settings.get("require_confirmation_above", 50000):
        alerts.append({
            "type": "unusual_amount",
            "risk": "medium",
            "description": f"Transaction amount MWK {amount:,.0f} exceeds your confirmation threshold"
        })
    
    # Check for rapid transactions
    if len(recent_txs) >= settings.get("max_daily_transactions", 10):
        alerts.append({
            "type": "rapid_transactions",
            "risk": "high",
            "description": f"You've made {len(recent_txs)} transactions in 24 hours"
        })
    
    # Check daily amount limit
    daily_total = sum(t.get("amount", 0) for t in recent_txs)
    if daily_total + amount > settings.get("max_daily_amount", 500000):
        alerts.append({
            "type": "daily_limit",
            "risk": "high",
            "description": f"Daily transaction limit would be exceeded"
        })
    
    # Check for new beneficiary
    beneficiary = await db.trusted_beneficiaries.find_one({
        "user_id": user_id,
        "meter_number": transaction.get("account_number"),
        "provider_code": transaction.get("provider_code")
    })
    
    if not beneficiary:
        alerts.append({
            "type": "new_beneficiary",
            "risk": "low",
            "description": "First time paying to this meter number"
        })
    
    # Check time restrictions
    if settings.get("enable_time_restrictions"):
        current_hour = datetime.now().hour
        start = settings.get("allowed_hours_start", 6)
        end = settings.get("allowed_hours_end", 22)
        if current_hour < start or current_hour > end:
            alerts.append({
                "type": "unusual_time",
                "risk": "medium",
                "description": f"Transaction at unusual time ({current_hour}:00)"
            })
    
    if alerts:
        highest_risk = "critical" if any(a["risk"] == "critical" for a in alerts) else \
                       "high" if any(a["risk"] == "high" for a in alerts) else \
                       "medium" if any(a["risk"] == "medium" for a in alerts) else "low"
        
        fraud_alert = FraudAlert(
            user_id=user_id,
            transaction_id=transaction.get("id"),
            alert_type=alerts[0]["type"],
            risk_level=highest_risk,
            description=alerts[0]["description"],
            details={"all_alerts": alerts}
        )
        
        await db.fraud_alerts.insert_one(fraud_alert.model_dump())
        return fraud_alert
    
    return None


@router.get("/settings")
async def get_security_settings(current_user: dict = Depends(get_current_user)):
    """Get user's security settings"""
    settings = await db.security_settings.find_one({"user_id": current_user["id"]}, {"_id": 0})
    if not settings:
        settings = UserSecuritySettings(user_id=current_user["id"]).model_dump()
        await db.security_settings.insert_one(settings)
    return settings


@router.put("/settings")
async def update_security_settings(
    require_confirmation_above: Optional[float] = None,
    enable_location_check: Optional[bool] = None,
    enable_time_restrictions: Optional[bool] = None,
    allowed_hours_start: Optional[int] = None,
    allowed_hours_end: Optional[int] = None,
    max_daily_transactions: Optional[int] = None,
    max_daily_amount: Optional[float] = None,
    notify_on_all_transactions: Optional[bool] = None,
    current_user: dict = Depends(get_current_user)
):
    """Update user's security settings"""
    update_data = {}
    if require_confirmation_above is not None:
        update_data["require_confirmation_above"] = require_confirmation_above
    if enable_location_check is not None:
        update_data["enable_location_check"] = enable_location_check
    if enable_time_restrictions is not None:
        update_data["enable_time_restrictions"] = enable_time_restrictions
    if allowed_hours_start is not None:
        update_data["allowed_hours_start"] = allowed_hours_start
    if allowed_hours_end is not None:
        update_data["allowed_hours_end"] = allowed_hours_end
    if max_daily_transactions is not None:
        update_data["max_daily_transactions"] = max_daily_transactions
    if max_daily_amount is not None:
        update_data["max_daily_amount"] = max_daily_amount
    if notify_on_all_transactions is not None:
        update_data["notify_on_all_transactions"] = notify_on_all_transactions
    
    await db.security_settings.update_one(
        {"user_id": current_user["id"]},
        {"$set": update_data},
        upsert=True
    )
    
    return {"success": True, "updated": update_data}


@router.get("/fraud-alerts")
async def get_fraud_alerts(current_user: dict = Depends(get_current_user)):
    """Get user's fraud alerts"""
    alerts = await db.fraud_alerts.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("created_at", -1).limit(50).to_list(50)
    return alerts


@router.put("/fraud-alerts/{alert_id}/resolve")
async def resolve_fraud_alert(
    alert_id: str,
    action_taken: str = "reviewed",
    current_user: dict = Depends(get_current_user)
):
    """Resolve a fraud alert"""
    await db.fraud_alerts.update_one(
        {"id": alert_id, "user_id": current_user["id"]},
        {"$set": {
            "is_resolved": True,
            "resolved_by": current_user["id"],
            "resolved_at": datetime.now(timezone.utc).isoformat(),
            "action_taken": action_taken
        }}
    )
    return {"success": True}


# ============== TRUSTED BENEFICIARIES ==============

@router.post("/beneficiaries")
async def add_trusted_beneficiary(
    meter_number: str,
    provider_code: str,
    nickname: str,
    customer_name: Optional[str] = None,
    current_user: dict = Depends(get_current_user)
):
    """Add a trusted beneficiary"""
    existing = await db.trusted_beneficiaries.find_one({
        "user_id": current_user["id"],
        "meter_number": meter_number,
        "provider_code": provider_code
    })
    
    if existing:
        return {"success": True, "message": "Beneficiary already exists", "beneficiary": existing}
    
    beneficiary = TrustedBeneficiary(
        user_id=current_user["id"],
        meter_number=meter_number,
        provider_code=provider_code,
        nickname=nickname,
        customer_name=customer_name
    )
    
    await db.trusted_beneficiaries.insert_one(beneficiary.model_dump())
    return {"success": True, "beneficiary": beneficiary.model_dump()}


@router.get("/beneficiaries")
async def get_trusted_beneficiaries(current_user: dict = Depends(get_current_user)):
    """Get user's trusted beneficiaries"""
    beneficiaries = await db.trusted_beneficiaries.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).to_list(100)
    return beneficiaries


@router.delete("/beneficiaries/{beneficiary_id}")
async def remove_trusted_beneficiary(beneficiary_id: str, current_user: dict = Depends(get_current_user)):
    """Remove a trusted beneficiary"""
    result = await db.trusted_beneficiaries.delete_one({
        "id": beneficiary_id,
        "user_id": current_user["id"]
    })
    if result.deleted_count == 0:
        raise HTTPException(status_code=404, detail="Beneficiary not found")
    return {"success": True}
