"""
Organization & Cheque Payment Routes
"""
import uuid
from datetime import datetime, timezone, timedelta
from typing import List
from fastapi import APIRouter, HTTPException, Depends

from models.schemas import (
    Organization, OrganizationMeter, ChequePaymentRequest,
    RegisterOrganization, AddOrganizationMeter, CreateChequeRequest, ApproveChequeRequest
)
from utils.database import db
from utils.auth import get_current_user, get_admin_user

router = APIRouter(prefix="/organizations", tags=["Organizations"])


@router.post("")
@router.post("/register")
async def register_organization(
    request: RegisterOrganization,
    current_user: dict = Depends(get_current_user)
):
    """Register a new organization"""
    existing = await db.organizations.find_one({"registration_number": request.registration_number})
    if existing:
        raise HTTPException(status_code=400, detail="Organization already registered")
    
    org = Organization(
        **request.model_dump(),
        created_by=current_user["id"]
    )
    
    await db.organizations.insert_one(org.model_dump())
    return {"success": True, "organization": org.model_dump()}


@router.get("/my")
async def get_my_organizations(current_user: dict = Depends(get_current_user)):
    """Get organizations for the current user (creator, contact, or all if admin)."""
    if current_user.get("is_admin"):
        query = {}
    else:
        or_filters = [{"created_by": current_user["id"]}]
        if current_user.get("email"):
            or_filters.append({"contact_email": current_user["email"]})
        if current_user.get("phone"):
            or_filters.append({"contact_phone": current_user["phone"]})
        query = {"$or": or_filters}
    orgs = await db.organizations.find(query, {"_id": 0}).to_list(50)
    return orgs


@router.get("/{org_id}")
async def get_organization(org_id: str, current_user: dict = Depends(get_current_user)):
    """Get organization details"""
    org = await db.organizations.find_one({"id": org_id}, {"_id": 0})
    if not org:
        raise HTTPException(status_code=404, detail="Organization not found")
    
    meters = await db.organization_meters.find(
        {"organization_id": org_id, "is_active": True},
        {"_id": 0}
    ).to_list(100)
    
    cheque_requests = await db.cheque_requests.find(
        {"organization_id": org_id},
        {"_id": 0}
    ).sort("created_at", -1).limit(20).to_list(20)
    
    return {
        "organization": org,
        "meters": meters,
        "cheque_requests": cheque_requests
    }


@router.post("/{org_id}/meters")
async def add_organization_meter(
    org_id: str,
    request: AddOrganizationMeter,
    current_user: dict = Depends(get_current_user)
):
    """Add a meter to an organization"""
    org = await db.organizations.find_one({"id": org_id})
    if not org:
        raise HTTPException(status_code=404, detail="Organization not found")
    
    meter = OrganizationMeter(
        organization_id=org_id,
        **request.model_dump()
    )
    
    await db.organization_meters.insert_one(meter.model_dump())
    return {"success": True, "meter": meter.model_dump()}


@router.post("/{org_id}/cheque-payment")
async def create_cheque_payment_request(
    org_id: str,
    request: CreateChequeRequest,
    current_user: dict = Depends(get_current_user)
):
    """Create a cheque payment request"""
    org = await db.organizations.find_one({"id": org_id})
    if not org:
        raise HTTPException(status_code=404, detail="Organization not found")
    
    if org["status"] != "approved":
        raise HTTPException(status_code=400, detail="Organization must be approved for cheque payments")
    
    total_amount = sum(m.get("amount", 0) for m in request.meters)
    
    cheque_request = ChequePaymentRequest(
        organization_id=org_id,
        meters=request.meters,
        total_amount=total_amount,
        cheque_number=request.cheque_number,
        cheque_date=request.cheque_date,
        bank_name=request.bank_name,
        notes=request.notes,
        submitted_by=current_user["id"]
    )
    
    await db.cheque_requests.insert_one(cheque_request.model_dump())
    return {"success": True, "cheque_request": cheque_request.model_dump()}


@router.get("/{org_id}/cheque-requests")
async def get_organization_cheque_requests(
    org_id: str,
    current_user: dict = Depends(get_current_user)
):
    """Get cheque requests for an organization"""
    requests = await db.cheque_requests.find(
        {"organization_id": org_id},
        {"_id": 0}
    ).sort("created_at", -1).to_list(100)
    return requests


@router.put("/cheque-requests/{request_id}/approve")
async def approve_cheque_request(
    request_id: str,
    request: ApproveChequeRequest,
    admin_user: dict = Depends(get_admin_user)
):
    """Approve or reject a cheque payment request (admin only)"""
    cheque_req = await db.cheque_requests.find_one({"id": request_id})
    if not cheque_req:
        raise HTTPException(status_code=404, detail="Cheque request not found")
    
    if cheque_req["status"] != "pending":
        raise HTTPException(status_code=400, detail="Request already processed")
    
    if request.approved:
        update_data = {
            "status": "approved",
            "approved_by": admin_user["id"],
            "approved_at": datetime.now(timezone.utc).isoformat()
        }
    else:
        update_data = {
            "status": "rejected",
            "rejection_reason": request.rejection_reason or "Not approved",
            "approved_by": admin_user["id"],
            "approved_at": datetime.now(timezone.utc).isoformat()
        }
    
    await db.cheque_requests.update_one({"id": request_id}, {"$set": update_data})
    return {"success": True, "status": update_data["status"]}


@router.post("/cheque-requests/{request_id}/process")
async def process_cheque_request(
    request_id: str,
    admin_user: dict = Depends(get_admin_user)
):
    """
    Process an approved cheque request — pays each meter for real via PayChangu
    and stores the token it returns. Never fabricates a token; meters that fail
    to fulfill are reported back and the request stays open for retry.
    """
    cheque_req = await db.cheque_requests.find_one({"id": request_id})
    if not cheque_req:
        raise HTTPException(status_code=404, detail="Cheque request not found")
    
    if cheque_req["status"] != "approved":
        raise HTTPException(status_code=400, detail="Request must be approved first")

    from services.paychangu_service import fulfill_utility_purchase

    tokens = []
    failures = []
    for meter in cheque_req["meters"]:
        txn_id = str(uuid.uuid4())
        reference = f"CHQ{datetime.now().strftime('%Y%m%d%H%M%S')}{txn_id[:6].upper()}"

        fulfillment = await fulfill_utility_purchase(
            provider_code=meter["provider_code"],
            account_number=meter["meter_number"],
            amount=meter["amount"],
            reference=reference,
        )
        if not fulfillment.get("success"):
            failures.append({
                "meter_number": meter["meter_number"],
                "provider_code": meter["provider_code"],
                "error": fulfillment.get("message", "Bill fulfillment failed"),
            })
            continue

        token = fulfillment.get("token")
        token_units = fulfillment.get("token_units")
        tokens.append({
            "meter_number": meter["meter_number"],
            "provider_code": meter["provider_code"],
            "amount": meter["amount"],
            "token": token,
            "units": token_units,
        })

        # Create transaction record
        tx = {
            "id": txn_id,
            "user_id": cheque_req["submitted_by"],
            "organization_id": cheque_req["organization_id"],
            "provider_code": meter["provider_code"],
            "account_number": meter["meter_number"],
            "amount": meter["amount"],
            "status": "success",
            "token": token,
            "token_units": token_units,
            "reference": reference,
            "payment_method": "cheque",
            "cheque_request_id": request_id,
            "created_at": datetime.now(timezone.utc).isoformat(),
            "completed_at": datetime.now(timezone.utc).isoformat()
        }
        await db.transactions.insert_one(tx)

    new_status = "completed" if not failures else "processing"
    await db.cheque_requests.update_one(
        {"id": request_id},
        {"$set": {
            "status": new_status,
            "processed_at": datetime.now(timezone.utc).isoformat(),
            "tokens": tokens,
            "processing_failures": failures,
        }}
    )
    
    return {"success": not failures, "tokens": tokens, "failures": failures}


# Admin routes
@router.get("")
async def get_all_organizations(
    status: str = None,
    admin_user: dict = Depends(get_admin_user)
):
    """Get all organizations (admin only)"""
    query = {}
    if status:
        query["status"] = status
    
    orgs = await db.organizations.find(query, {"_id": 0}).to_list(200)
    return orgs


@router.put("/{org_id}/approve")
async def approve_organization(
    org_id: str,
    approved: bool = True,
    credit_limit: float = 0,
    admin_user: dict = Depends(get_admin_user)
):
    """Approve or reject an organization (admin only)"""
    org = await db.organizations.find_one({"id": org_id})
    if not org:
        raise HTTPException(status_code=404, detail="Organization not found")
    
    if approved:
        update_data = {
            "status": "approved",
            "credit_limit": credit_limit,
            "approved_by": admin_user["id"],
            "approved_at": datetime.now(timezone.utc).isoformat()
        }
    else:
        update_data = {
            "status": "rejected",
            "approved_by": admin_user["id"],
            "approved_at": datetime.now(timezone.utc).isoformat()
        }
    
    await db.organizations.update_one({"id": org_id}, {"$set": update_data})
    return {"success": True, "status": update_data["status"]}
