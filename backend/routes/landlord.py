"""
Landlord & Tenant Routes
Property management, unit meters, tenant invites, and billing.
"""
import uuid
from datetime import datetime, timezone
from fastapi import APIRouter, HTTPException, Depends

from models.schemas import (
    LandlordPropertyCreate, LandlordUnitCreate,
    TenantInviteCreate, TenantBillCreate, CreateLandlordPayment,
)
from services.landlord_payment_service import (
    LANDLORD_PAYMENT_METHODS,
    create_paychangu_bulk_payment,
    create_wallet_bulk_payment,
)
from utils.database import db
from utils.auth import get_current_user

router = APIRouter(prefix="/landlord", tags=["Landlord & Tenant"])


@router.get("/properties")
async def list_properties(current_user: dict = Depends(get_current_user)):
    """Properties owned by landlord or where user is a tenant."""
    owned = await db.landlord_properties.find(
        {"landlord_id": current_user["id"], "is_active": True},
        {"_id": 0}
    ).to_list(50)

    tenant_of = await db.landlord_tenants.find(
        {"tenant_user_id": current_user["id"], "status": "active"},
        {"_id": 0}
    ).to_list(50)

    tenant_property_ids = [t["property_id"] for t in tenant_of]
    if tenant_property_ids:
        rented = await db.landlord_properties.find(
            {"id": {"$in": tenant_property_ids}, "is_active": True},
            {"_id": 0}
        ).to_list(50)
    else:
        rented = []

    return {"owned": owned, "rented": rented, "tenant_assignments": tenant_of}


@router.post("/properties")
async def create_property(
    request: LandlordPropertyCreate,
    current_user: dict = Depends(get_current_user)
):
    prop = {
        "id": str(uuid.uuid4()),
        "landlord_id": current_user["id"],
        "landlord_name": current_user.get("full_name", ""),
        "name": request.name,
        "address": request.address,
        "district": request.district,
        "description": request.description,
        "units": [],
        "is_active": True,
        "created_at": datetime.now(timezone.utc).isoformat(),
    }
    await db.landlord_properties.insert_one(prop)
    return {"success": True, "property": {k: v for k, v in prop.items()}}


@router.post("/properties/{property_id}/units")
async def add_unit(
    property_id: str,
    request: LandlordUnitCreate,
    current_user: dict = Depends(get_current_user)
):
    prop = await db.landlord_properties.find_one({"id": property_id, "landlord_id": current_user["id"]})
    if not prop:
        raise HTTPException(status_code=404, detail="Property not found")

    unit = {
        "id": str(uuid.uuid4()),
        "unit_name": request.unit_name,
        "meter_number": request.meter_number,
        "provider_code": request.provider_code,
        "monthly_rent": request.monthly_rent,
        "tenant": None,
        "created_at": datetime.now(timezone.utc).isoformat(),
    }

    await db.landlord_properties.update_one(
        {"id": property_id},
        {"$push": {"units": unit}}
    )
    return {"success": True, "unit": unit}


@router.post("/tenants/invite")
async def invite_tenant(
    request: TenantInviteCreate,
    current_user: dict = Depends(get_current_user)
):
    prop = await db.landlord_properties.find_one(
        {"landlord_id": current_user["id"], "units.id": request.unit_id},
        {"_id": 0}
    )
    if not prop:
        raise HTTPException(status_code=404, detail="Property or unit not found")

    tenant_user = await db.users.find_one({"phone": request.tenant_phone}, {"_id": 0})
    tenant_user_id = tenant_user["id"] if tenant_user else None

    invite = {
        "id": str(uuid.uuid4()),
        "property_id": prop["id"],
        "property_name": prop["name"],
        "unit_id": request.unit_id,
        "landlord_id": current_user["id"],
        "tenant_name": request.tenant_name,
        "tenant_phone": request.tenant_phone,
        "tenant_user_id": tenant_user_id,
        "status": "active",
        "created_at": datetime.now(timezone.utc).isoformat(),
    }
    await db.landlord_tenants.insert_one(invite)

    await db.landlord_properties.update_one(
        {"id": prop["id"], "units.id": request.unit_id},
        {"$set": {"units.$.tenant": {
            "name": request.tenant_name,
            "phone": request.tenant_phone,
            "user_id": tenant_user_id,
            "invited_at": datetime.now(timezone.utc).isoformat(),
        }}}
    )

    if tenant_user_id:
        await db.notifications.insert_one({
            "id": str(uuid.uuid4()),
            "user_id": tenant_user_id,
            "title": "Landlord Invitation",
            "message": f"You've been added as tenant at {prop['name']} by {current_user.get('full_name', 'your landlord')}.",
            "type": "landlord_invite",
            "is_read": False,
            "created_at": datetime.now(timezone.utc).isoformat(),
        })

    return {"success": True, "invite": {k: v for k, v in invite.items()}}


@router.post("/bills")
async def create_tenant_bill(
    request: TenantBillCreate,
    current_user: dict = Depends(get_current_user)
):
    prop = await db.landlord_properties.find_one(
        {"landlord_id": current_user["id"], "units.id": request.unit_id},
        {"_id": 0}
    )
    if not prop:
        raise HTTPException(status_code=404, detail="Property or unit not found")

    unit = next((u for u in prop.get("units", []) if u["id"] == request.unit_id), None)
    tenant = unit.get("tenant") if unit else None

    bill = {
        "id": str(uuid.uuid4()),
        "property_id": prop["id"],
        "property_name": prop["name"],
        "unit_id": request.unit_id,
        "unit_name": unit["unit_name"] if unit else "",
        "landlord_id": current_user["id"],
        "tenant_user_id": tenant.get("user_id") if tenant else None,
        "tenant_phone": tenant.get("phone") if tenant else None,
        "amount": request.amount,
        "bill_type": request.bill_type,
        "due_date": request.due_date,
        "description": request.description,
        "status": "pending",
        "created_at": datetime.now(timezone.utc).isoformat(),
    }
    await db.landlord_bills.insert_one(bill)

    if bill.get("tenant_user_id"):
        await db.notifications.insert_one({
            "id": str(uuid.uuid4()),
            "user_id": bill["tenant_user_id"],
            "title": "New Utility Bill",
            "message": f"MWK {request.amount:,.0f} {request.bill_type} bill due at {prop['name']}.",
            "type": "tenant_bill",
            "is_read": False,
            "created_at": datetime.now(timezone.utc).isoformat(),
        })

    return {"success": True, "bill": {k: v for k, v in bill.items()}}


@router.get("/bills")
async def list_bills(current_user: dict = Depends(get_current_user)):
    """Bills for landlord (created) or tenant (assigned)."""
    as_landlord = await db.landlord_bills.find(
        {"landlord_id": current_user["id"]},
        {"_id": 0}
    ).sort("created_at", -1).to_list(50)

    as_tenant = await db.landlord_bills.find(
        {"tenant_user_id": current_user["id"]},
        {"_id": 0}
    ).sort("created_at", -1).to_list(50)

    return {"as_landlord": as_landlord, "as_tenant": as_tenant}


@router.get("/units")
async def list_payable_units(current_user: dict = Depends(get_current_user)):
    """All rental units with meters, flattened for bulk payment selection."""
    props = await db.landlord_properties.find(
        {"landlord_id": current_user["id"], "is_active": True},
        {"_id": 0},
    ).to_list(100)

    units = []
    for prop in props:
        for unit in prop.get("units", []):
            meter_number = (unit.get("meter_number") or "").strip()
            if not meter_number:
                continue
            units.append(
                {
                    "unit_id": unit["id"],
                    "unit_name": unit.get("unit_name", ""),
                    "meter_number": meter_number,
                    "provider_code": unit.get("provider_code", "ESCOM"),
                    "property_id": prop["id"],
                    "property_name": prop["name"],
                    "property_address": prop.get("address"),
                    "tenant": unit.get("tenant"),
                }
            )
    return {"units": units, "count": len(units)}


@router.post("/payments")
async def create_landlord_payment(
    request: CreateLandlordPayment,
    current_user: dict = Depends(get_current_user),
):
    """Pay utilities for multiple rental units in one checkout."""
    method = (request.payment_method or "paychangu").lower()
    if method not in LANDLORD_PAYMENT_METHODS:
        raise HTTPException(
            status_code=400,
            detail=f"Invalid payment method. Choose one of: {', '.join(sorted(LANDLORD_PAYMENT_METHODS))}",
        )

    items = [m.model_dump() for m in request.meters]

    if method == "wallet":
        return await create_wallet_bulk_payment(
            current_user["id"],
            items,
            current_user["id"],
            customer_name=current_user.get("full_name"),
        )

    return await create_paychangu_bulk_payment(
        current_user["id"],
        items,
        current_user["id"],
    )
