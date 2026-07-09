"""
Notifications Routes
"""
import uuid
from datetime import datetime, timezone
from fastapi import APIRouter, HTTPException, Depends

from models.schemas import PushSubscription, NotificationSettings
from utils.database import db
from utils.auth import get_current_user
from utils.config import VAPID_PUBLIC_KEY
from services.push_service import create_and_deliver_notification

router = APIRouter(prefix="/notifications", tags=["Notifications"])


async def create_notification(user_id: str, title: str, message: str, notification_type: str, data: dict = None):
    """Create a notification for a user and attempt push delivery."""
    return await create_and_deliver_notification(
        user_id=user_id,
        title=title,
        message=message,
        notification_type=notification_type,
        data=data,
    )


@router.get("")
async def get_notifications(
    limit: int = 20,
    unread_only: bool = False,
    current_user: dict = Depends(get_current_user)
):
    """Get user's notifications"""
    query = {"user_id": current_user["id"]}
    if unread_only:
        query["is_read"] = False
    
    notifications = await db.notifications.find(
        query, {"_id": 0}
    ).sort("created_at", -1).limit(limit).to_list(limit)
    
    unread_count = await db.notifications.count_documents({
        "user_id": current_user["id"],
        "is_read": False
    })
    
    return {"notifications": notifications, "unread_count": unread_count}


@router.put("/{notification_id}/read")
async def mark_notification_read(notification_id: str, current_user: dict = Depends(get_current_user)):
    """Mark a notification as read"""
    await db.notifications.update_one(
        {"id": notification_id, "user_id": current_user["id"]},
        {"$set": {"is_read": True}}
    )
    return {"success": True}


@router.put("/read-all")
async def mark_all_notifications_read(current_user: dict = Depends(get_current_user)):
    """Mark all notifications as read"""
    await db.notifications.update_many(
        {"user_id": current_user["id"], "is_read": False},
        {"$set": {"is_read": True}}
    )
    return {"success": True}


@router.get("/settings")
async def get_notification_settings(current_user: dict = Depends(get_current_user)):
    """Get user's notification settings"""
    settings = await db.notification_settings.find_one({"user_id": current_user["id"]}, {"_id": 0})
    if not settings:
        settings = NotificationSettings(user_id=current_user["id"]).model_dump()
        await db.notification_settings.insert_one(settings)
    return settings


@router.put("/settings")
async def update_notification_settings(
    payment_notifications: bool = None,
    expiry_notifications: bool = None,
    expiry_days_before: int = None,
    current_user: dict = Depends(get_current_user)
):
    """Update notification settings"""
    update_data = {}
    if payment_notifications is not None:
        update_data["payment_notifications"] = payment_notifications
    if expiry_notifications is not None:
        update_data["expiry_notifications"] = expiry_notifications
    if expiry_days_before is not None:
        update_data["expiry_days_before"] = expiry_days_before
    
    await db.notification_settings.update_one(
        {"user_id": current_user["id"]},
        {"$set": update_data},
        upsert=True
    )
    return {"success": True}


@router.post("/subscribe")
async def subscribe_push_notifications(
    subscription: PushSubscription,
    current_user: dict = Depends(get_current_user)
):
    """Subscribe to push notifications"""
    await db.notification_settings.update_one(
        {"user_id": current_user["id"]},
        {"$set": {"push_subscription": subscription.model_dump()}},
        upsert=True
    )
    return {"success": True, "message": "Push notifications enabled"}


@router.post("/unsubscribe")
async def unsubscribe_push_notifications(current_user: dict = Depends(get_current_user)):
    """Unsubscribe from push notifications"""
    await db.notification_settings.update_one(
        {"user_id": current_user["id"]},
        {"$set": {"push_subscription": None}}
    )
    return {"success": True, "message": "Push notifications disabled"}


@router.get("/vapid-public-key")
async def get_vapid_public_key():
    """Public VAPID key for browser Web Push subscription."""
    if not VAPID_PUBLIC_KEY:
        return {"enabled": False, "public_key": None}
    return {"enabled": True, "public_key": VAPID_PUBLIC_KEY}
