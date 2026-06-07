"""
Community Reporting Routes
Outage, fault, and neighborhood utility issue reporting.
"""
import uuid
from datetime import datetime, timezone
from typing import Optional
from fastapi import APIRouter, HTTPException, Depends, Query

from models.schemas import CommunityReportCreate, CommunityReportUpdate
from utils.database import db
from utils.auth import get_current_user

router = APIRouter(prefix="/community", tags=["Community Reporting"])

REPORT_TYPES = ["outage", "leak", "meter_fault", "billing_issue", "other"]


@router.get("/reports")
async def list_reports(
    area: Optional[str] = Query(None),
    provider_code: Optional[str] = Query(None),
    report_type: Optional[str] = Query(None),
    limit: int = Query(50, le=100),
    current_user: dict = Depends(get_current_user)
):
    query = {"status": {"$ne": "hidden"}}
    if area:
        query["area"] = {"$regex": area, "$options": "i"}
    if provider_code:
        query["provider_code"] = provider_code
    if report_type:
        query["report_type"] = report_type

    reports = await db.community_reports.find(query, {"_id": 0}).sort("created_at", -1).limit(limit).to_list(limit)

    for report in reports:
        report["user_upvoted"] = current_user["id"] in report.get("upvotes", [])

    return reports


@router.get("/reports/mine")
async def my_reports(current_user: dict = Depends(get_current_user)):
    reports = await db.community_reports.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("created_at", -1).to_list(50)
    return reports


@router.post("/reports")
async def create_report(
    report: CommunityReportCreate,
    current_user: dict = Depends(get_current_user)
):
    if report.report_type not in REPORT_TYPES:
        raise HTTPException(status_code=400, detail=f"Invalid report type. Use: {', '.join(REPORT_TYPES)}")

    doc = {
        "id": str(uuid.uuid4()),
        "user_id": current_user["id"],
        "reporter_name": current_user.get("full_name", "Anonymous"),
        "report_type": report.report_type,
        "provider_code": report.provider_code,
        "title": report.title,
        "description": report.description,
        "area": report.area,
        "district": report.district,
        "location_notes": report.location_notes,
        "status": "submitted",
        "upvotes": [],
        "upvote_count": 0,
        "created_at": datetime.now(timezone.utc).isoformat(),
    }
    await db.community_reports.insert_one(doc)
    return {"success": True, "report": {k: v for k, v in doc.items()}}


@router.post("/reports/{report_id}/upvote")
async def upvote_report(report_id: str, current_user: dict = Depends(get_current_user)):
    report = await db.community_reports.find_one({"id": report_id}, {"_id": 0})
    if not report:
        raise HTTPException(status_code=404, detail="Report not found")

    upvotes = report.get("upvotes", [])
    if current_user["id"] in upvotes:
        upvotes.remove(current_user["id"])
    else:
        upvotes.append(current_user["id"])

    await db.community_reports.update_one(
        {"id": report_id},
        {"$set": {"upvotes": upvotes, "upvote_count": len(upvotes)}}
    )
    return {"success": True, "upvote_count": len(upvotes), "user_upvoted": current_user["id"] in upvotes}


@router.patch("/reports/{report_id}")
async def update_report_status(
    report_id: str,
    update: CommunityReportUpdate,
    current_user: dict = Depends(get_current_user)
):
    report = await db.community_reports.find_one({"id": report_id}, {"_id": 0})
    if not report:
        raise HTTPException(status_code=404, detail="Report not found")

    is_owner = report["user_id"] == current_user["id"]
    is_admin = current_user.get("is_admin", False)
    if not is_owner and not is_admin:
        raise HTTPException(status_code=403, detail="Not authorized")

    updates = {}
    if update.status:
        updates["status"] = update.status
        updates["updated_at"] = datetime.now(timezone.utc).isoformat()

    if updates:
        await db.community_reports.update_one({"id": report_id}, {"$set": updates})

    return {"success": True, "report_id": report_id, **updates}


@router.get("/stats")
async def community_stats(current_user: dict = Depends(get_current_user)):
    """Summary stats for community reporting dashboard."""
    pipeline = [
        {"$match": {"status": {"$ne": "hidden"}}},
        {"$group": {
            "_id": "$report_type",
            "count": {"$sum": 1},
            "open": {"$sum": {"$cond": [{"$in": ["$status", ["submitted", "acknowledged", "in_progress"]]}, 1, 0]}}
        }}
    ]
    by_type = await db.community_reports.aggregate(pipeline).to_list(20)
    total = await db.community_reports.count_documents({"status": {"$ne": "hidden"}})
    open_count = await db.community_reports.count_documents(
        {"status": {"$in": ["submitted", "acknowledged", "in_progress"]}}
    )
    return {"total_reports": total, "open_reports": open_count, "by_type": by_type}
