"""
Bill Reminders & Scheduling Routes
- Create scheduled/recurring payments
- Bill reminders
- Due date tracking
- Calendar view
"""
from fastapi import APIRouter, HTTPException, Depends
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from pydantic import BaseModel
from typing import Optional, List
from datetime import datetime, timezone, timedelta
from enum import Enum
import uuid
import os
from jose import jwt, JWTError

router = APIRouter(prefix="/scheduling", tags=["Scheduling"])

from utils.database import db
from utils.amount_limits import validate_scheduled_amount

# JWT Config
from utils.auth import assert_session_active, touch_user_activity
from utils.config import JWT_SECRET, JWT_ALGORITHM

security = HTTPBearer(auto_error=False)

class FrequencyType(str, Enum):
    once = "once"
    daily = "daily"
    weekly = "weekly"
    monthly = "monthly"
    custom = "custom"

class ReminderType(str, Enum):
    before_due = "before_due"
    low_balance = "low_balance"
    custom = "custom"

# Models
class ScheduledPaymentCreate(BaseModel):
    provider_code: str
    account_number: str
    amount: float
    frequency: FrequencyType
    start_date: str
    end_date: Optional[str] = None
    custom_days: Optional[int] = None
    enabled: bool = True
    nickname: Optional[str] = None

class ReminderCreate(BaseModel):
    reminder_type: ReminderType
    provider_code: Optional[str] = None
    account_number: Optional[str] = None
    days_before: int = 3
    threshold: Optional[float] = None
    message: Optional[str] = None
    enabled: bool = True

class DueDateCreate(BaseModel):
    provider_code: str
    account_number: str
    due_day: int
    nickname: Optional[str] = None

# Auth dependency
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
        assert_session_active(user)
        await touch_user_activity(user_id)
        return user
    except JWTError:
        raise HTTPException(status_code=401, detail="Invalid token")

# Routes - Scheduled Payments
@router.get("/scheduled")
async def get_scheduled_payments(current_user: dict = Depends(get_current_user)):
    """Get all scheduled payments"""
    schedules = await db.scheduled_payments.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("next_run", 1).to_list(100)
    
    return schedules

@router.post("/scheduled")
async def create_scheduled_payment(
    payment: ScheduledPaymentCreate,
    current_user: dict = Depends(get_current_user)
):
    """Create a new scheduled payment"""
    await validate_scheduled_amount(
        current_user["id"], payment.amount, payment.provider_code
    )
    
    try:
        start = datetime.fromisoformat(payment.start_date.replace('Z', '+00:00'))
    except:
        raise HTTPException(status_code=400, detail="Invalid start date format")
    
    now = datetime.now(timezone.utc)
    next_run = start if start > now else now
    
    schedule_id = str(uuid.uuid4())
    
    schedule = {
        "id": schedule_id,
        "user_id": current_user["id"],
        "provider_code": payment.provider_code,
        "account_number": payment.account_number,
        "amount": payment.amount,
        "frequency": payment.frequency.value,
        "start_date": payment.start_date,
        "end_date": payment.end_date,
        "custom_days": payment.custom_days,
        "enabled": payment.enabled,
        "nickname": payment.nickname or f"{payment.provider_code} - {payment.account_number}",
        "next_run": next_run.isoformat(),
        "last_run": None,
        "run_count": 0,
        "created_at": datetime.now(timezone.utc).isoformat()
    }
    
    await db.scheduled_payments.insert_one(schedule)
    schedule.pop("_id", None)
    
    return {"success": True, "schedule": schedule}

@router.put("/scheduled/{schedule_id}")
async def update_scheduled_payment(
    schedule_id: str,
    payment: ScheduledPaymentCreate,
    current_user: dict = Depends(get_current_user)
):
    """Update a scheduled payment"""
    existing = await db.scheduled_payments.find_one({
        "id": schedule_id,
        "user_id": current_user["id"]
    })
    
    if not existing:
        raise HTTPException(status_code=404, detail="Schedule not found")

    await validate_scheduled_amount(
        current_user["id"], payment.amount, payment.provider_code
    )

    await db.scheduled_payments.update_one(
        {"id": schedule_id},
        {"$set": {
            "provider_code": payment.provider_code,
            "account_number": payment.account_number,
            "amount": payment.amount,
            "frequency": payment.frequency.value,
            "start_date": payment.start_date,
            "end_date": payment.end_date,
            "custom_days": payment.custom_days,
            "enabled": payment.enabled,
            "nickname": payment.nickname,
            "updated_at": datetime.now(timezone.utc).isoformat()
        }}
    )
    
    return {"success": True}

@router.delete("/scheduled/{schedule_id}")
async def delete_scheduled_payment(
    schedule_id: str,
    current_user: dict = Depends(get_current_user)
):
    """Delete a scheduled payment"""
    result = await db.scheduled_payments.delete_one({
        "id": schedule_id,
        "user_id": current_user["id"]
    })
    
    if result.deleted_count == 0:
        raise HTTPException(status_code=404, detail="Schedule not found")
    
    return {"success": True}

@router.put("/scheduled/{schedule_id}/toggle")
async def toggle_scheduled_payment(
    schedule_id: str,
    current_user: dict = Depends(get_current_user)
):
    """Enable/disable a scheduled payment"""
    schedule = await db.scheduled_payments.find_one({
        "id": schedule_id,
        "user_id": current_user["id"]
    }, {"_id": 0})
    
    if not schedule:
        raise HTTPException(status_code=404, detail="Schedule not found")
    
    new_status = not schedule["enabled"]
    await db.scheduled_payments.update_one(
        {"id": schedule_id},
        {"$set": {"enabled": new_status}}
    )
    
    return {"success": True, "enabled": new_status}

# Routes - Reminders
@router.get("/reminders")
async def get_reminders(current_user: dict = Depends(get_current_user)):
    """Get all reminders"""
    reminders = await db.reminders.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).to_list(100)
    
    return reminders

@router.post("/reminders")
async def create_reminder(
    reminder: ReminderCreate,
    current_user: dict = Depends(get_current_user)
):
    """Create a new reminder"""
    reminder_id = str(uuid.uuid4())
    
    reminder_doc = {
        "id": reminder_id,
        "user_id": current_user["id"],
        "reminder_type": reminder.reminder_type.value,
        "provider_code": reminder.provider_code,
        "account_number": reminder.account_number,
        "days_before": reminder.days_before,
        "threshold": reminder.threshold,
        "message": reminder.message,
        "enabled": reminder.enabled,
        "created_at": datetime.now(timezone.utc).isoformat()
    }
    
    await db.reminders.insert_one(reminder_doc)
    reminder_doc.pop("_id", None)
    
    return {"success": True, "reminder": reminder_doc}

@router.delete("/reminders/{reminder_id}")
async def delete_reminder(
    reminder_id: str,
    current_user: dict = Depends(get_current_user)
):
    """Delete a reminder"""
    result = await db.reminders.delete_one({
        "id": reminder_id,
        "user_id": current_user["id"]
    })
    
    if result.deleted_count == 0:
        raise HTTPException(status_code=404, detail="Reminder not found")
    
    return {"success": True}

# Routes - Due Dates
@router.get("/due-dates")
async def get_due_dates(current_user: dict = Depends(get_current_user)):
    """Get all tracked due dates"""
    due_dates = await db.due_dates.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).to_list(100)
    
    today = datetime.now(timezone.utc)
    for dd in due_dates:
        due_day = dd["due_day"]
        try:
            if today.day <= due_day:
                next_due = today.replace(day=due_day, hour=0, minute=0, second=0, microsecond=0)
            else:
                if today.month == 12:
                    next_due = today.replace(year=today.year + 1, month=1, day=min(due_day, 28), hour=0, minute=0, second=0, microsecond=0)
                else:
                    next_due = today.replace(month=today.month + 1, day=min(due_day, 28), hour=0, minute=0, second=0, microsecond=0)
            
            dd["next_due_date"] = next_due.isoformat()
            dd["days_until_due"] = (next_due.date() - today.date()).days
        except:
            dd["next_due_date"] = None
            dd["days_until_due"] = None
    
    return due_dates

@router.post("/due-dates")
async def create_due_date(
    due_date: DueDateCreate,
    current_user: dict = Depends(get_current_user)
):
    """Track a new due date"""
    if due_date.due_day < 1 or due_date.due_day > 31:
        raise HTTPException(status_code=400, detail="Due day must be between 1 and 31")
    
    due_date_id = str(uuid.uuid4())
    
    due_date_doc = {
        "id": due_date_id,
        "user_id": current_user["id"],
        "provider_code": due_date.provider_code,
        "account_number": due_date.account_number,
        "due_day": due_date.due_day,
        "nickname": due_date.nickname or f"{due_date.provider_code} - {due_date.account_number}",
        "created_at": datetime.now(timezone.utc).isoformat()
    }
    
    await db.due_dates.insert_one(due_date_doc)
    due_date_doc.pop("_id", None)
    
    return {"success": True, "due_date": due_date_doc}

@router.delete("/due-dates/{due_date_id}")
async def delete_due_date(
    due_date_id: str,
    current_user: dict = Depends(get_current_user)
):
    """Stop tracking a due date"""
    result = await db.due_dates.delete_one({
        "id": due_date_id,
        "user_id": current_user["id"]
    })
    
    if result.deleted_count == 0:
        raise HTTPException(status_code=404, detail="Due date not found")
    
    return {"success": True}

# Routes - Calendar View
@router.get("/calendar")
async def get_calendar(
    month: Optional[int] = None,
    year: Optional[int] = None,
    current_user: dict = Depends(get_current_user)
):
    """Get calendar view of scheduled payments and due dates"""
    now = datetime.now(timezone.utc)
    target_month = month or now.month
    target_year = year or now.year
    
    start_of_month = datetime(target_year, target_month, 1, tzinfo=timezone.utc)
    if target_month == 12:
        end_of_month = datetime(target_year + 1, 1, 1, tzinfo=timezone.utc)
    else:
        end_of_month = datetime(target_year, target_month + 1, 1, tzinfo=timezone.utc)
    
    due_dates = await db.due_dates.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).to_list(100)
    
    schedules = await db.scheduled_payments.find(
        {"user_id": current_user["id"], "enabled": True},
        {"_id": 0}
    ).to_list(100)
    
    transactions = await db.transactions.find({
        "user_id": current_user["id"],
        "status": "success",
        "created_at": {"$gte": start_of_month.isoformat(), "$lt": end_of_month.isoformat()}
    }, {"_id": 0}).to_list(100)
    
    events = []
    
    for dd in due_dates:
        events.append({
            "type": "due_date",
            "day": dd["due_day"],
            "title": f"{dd['nickname']} Due",
            "provider_code": dd["provider_code"],
            "account_number": dd["account_number"]
        })
    
    for schedule in schedules:
        if schedule.get("next_run"):
            try:
                next_run = datetime.fromisoformat(schedule["next_run"].replace('Z', '+00:00'))
                if next_run.month == target_month and next_run.year == target_year:
                    events.append({
                        "type": "scheduled",
                        "day": next_run.day,
                        "title": f"Scheduled: {schedule['nickname']}",
                        "amount": schedule["amount"],
                        "provider_code": schedule["provider_code"]
                    })
            except:
                pass
    
    for tx in transactions:
        try:
            tx_date = datetime.fromisoformat(tx["created_at"].replace('Z', '+00:00'))
            events.append({
                "type": "completed",
                "day": tx_date.day,
                "title": f"Paid: {tx['provider_code']}",
                "amount": tx["amount"],
                "reference": tx.get("reference")
            })
        except:
            pass
    
    return {
        "month": target_month,
        "year": target_year,
        "events": events
    }

@router.get("/upcoming")
async def get_upcoming_payments(
    days: int = 7,
    current_user: dict = Depends(get_current_user)
):
    """Get upcoming scheduled payments and due dates"""
    now = datetime.now(timezone.utc)
    end_date = now + timedelta(days=days)
    
    upcoming = []
    
    due_dates = await db.due_dates.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).to_list(100)
    
    for dd in due_dates:
        due_day = dd["due_day"]
        if now.day <= due_day <= now.day + days:
            upcoming.append({
                "type": "due_date",
                "date": now.replace(day=due_day).isoformat(),
                "days_until": due_day - now.day,
                "title": dd["nickname"],
                "provider_code": dd["provider_code"],
                "account_number": dd["account_number"]
            })
    
    schedules = await db.scheduled_payments.find({
        "user_id": current_user["id"],
        "enabled": True,
        "next_run": {"$lte": end_date.isoformat()}
    }, {"_id": 0}).to_list(100)
    
    for schedule in schedules:
        try:
            next_run = datetime.fromisoformat(schedule["next_run"].replace('Z', '+00:00'))
            upcoming.append({
                "type": "scheduled",
                "date": schedule["next_run"],
                "days_until": (next_run.date() - now.date()).days,
                "title": schedule["nickname"],
                "amount": schedule["amount"],
                "provider_code": schedule["provider_code"],
                "account_number": schedule["account_number"]
            })
        except:
            pass
    
    upcoming.sort(key=lambda x: x["date"])
    
    return upcoming

# Export for initialization
def init_router(database=None, auth_dependency=None):
    """Initialize router - for compatibility with server.py"""
    return router
