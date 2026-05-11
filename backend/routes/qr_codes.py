"""
QR Code Routes
- Generate QR for payments
- Scan meter QR codes
- Share tokens via QR
"""
from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import Response
from pydantic import BaseModel
from typing import Optional
from datetime import datetime, timezone
import uuid
import json
import base64

router = APIRouter(prefix="/qr", tags=["QR Codes"])

# Models
class QRPaymentRequest(BaseModel):
    provider_code: str
    account_number: str
    amount: Optional[float] = None
    description: Optional[str] = None

class QRTokenShare(BaseModel):
    transaction_id: str

# Dependency injection
db = None
get_current_user = None

def init_router(database, auth_dependency):
    global db, get_current_user
    db = database
    get_current_user = auth_dependency
    return router

def generate_qr_code(data: str, size: int = 200) -> bytes:
    """Generate QR code as PNG bytes using qrcode library"""
    try:
        import qrcode
        from io import BytesIO
        
        qr = qrcode.QRCode(
            version=1,
            error_correction=qrcode.constants.ERROR_CORRECT_L,
            box_size=10,
            border=4,
        )
        qr.add_data(data)
        qr.make(fit=True)
        
        img = qr.make_image(fill_color="black", back_color="white")
        
        buffer = BytesIO()
        img.save(buffer, format='PNG')
        return buffer.getvalue()
    except ImportError:
        # Fallback: return a simple SVG QR placeholder
        return generate_simple_qr_svg(data, size)

def generate_simple_qr_svg(data: str, size: int = 200) -> bytes:
    """Generate a simple QR-like SVG (fallback when qrcode not available)"""
    # This creates a simple visual representation
    # In production, use the qrcode library
    encoded = base64.b64encode(data.encode()).decode()[:20]
    
    svg = f'''<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 {size} {size}">
    <rect width="100%" height="100%" fill="white"/>
    <rect x="20" y="20" width="60" height="60" fill="black"/>
    <rect x="30" y="30" width="40" height="40" fill="white"/>
    <rect x="40" y="40" width="20" height="20" fill="black"/>
    <rect x="{size-80}" y="20" width="60" height="60" fill="black"/>
    <rect x="{size-70}" y="30" width="40" height="40" fill="white"/>
    <rect x="{size-60}" y="40" width="20" height="20" fill="black"/>
    <rect x="20" y="{size-80}" width="60" height="60" fill="black"/>
    <rect x="30" y="{size-70}" width="40" height="40" fill="white"/>
    <rect x="40" y="{size-60}" width="20" height="20" fill="black"/>
    <text x="{size//2}" y="{size//2}" text-anchor="middle" font-size="10" fill="black">QR: {encoded}</text>
</svg>'''
    return svg.encode()

# Routes
@router.post("/generate/payment")
async def generate_payment_qr(
    request: QRPaymentRequest,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Generate QR code for receiving payment"""
    # Create QR data
    qr_id = str(uuid.uuid4())
    qr_data = {
        "type": "smartpay_payment",
        "id": qr_id,
        "provider_code": request.provider_code,
        "account_number": request.account_number,
        "amount": request.amount,
        "description": request.description,
        "created_by": current_user["id"],
        "created_at": datetime.now(timezone.utc).isoformat()
    }
    
    # Store QR code reference
    await db.qr_codes.insert_one({
        **qr_data,
        "scan_count": 0,
        "expires_at": None  # No expiry for payment QRs
    })
    
    # Generate QR code
    qr_content = json.dumps(qr_data)
    
    return {
        "success": True,
        "qr_id": qr_id,
        "qr_data": qr_data,
        "qr_url": f"/api/qr/image/{qr_id}"
    }

@router.get("/image/{qr_id}")
async def get_qr_image(qr_id: str, size: int = 300):
    """Get QR code image"""
    qr_record = await db.qr_codes.find_one({"id": qr_id}, {"_id": 0})
    
    if not qr_record:
        raise HTTPException(status_code=404, detail="QR code not found")
    
    # Update scan count
    await db.qr_codes.update_one({"id": qr_id}, {"$inc": {"scan_count": 1}})
    
    # Generate QR image
    qr_content = json.dumps({
        "type": qr_record.get("type", "smartpay_payment"),
        "id": qr_id,
        "provider_code": qr_record.get("provider_code"),
        "account_number": qr_record.get("account_number"),
        "amount": qr_record.get("amount"),
        "token": qr_record.get("token")
    })
    
    qr_bytes = generate_qr_code(qr_content, size)
    
    # Determine content type
    if qr_bytes.startswith(b'<?xml'):
        media_type = "image/svg+xml"
    else:
        media_type = "image/png"
    
    return Response(content=qr_bytes, media_type=media_type)

@router.post("/generate/token")
async def generate_token_qr(
    request: QRTokenShare,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Generate QR code to share a token"""
    # Get transaction
    tx = await db.transactions.find_one({
        "id": request.transaction_id,
        "user_id": current_user["id"],
        "status": "success"
    }, {"_id": 0})
    
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")
    
    if not tx.get("token"):
        raise HTTPException(status_code=400, detail="Transaction has no token")
    
    # Create QR data
    qr_id = str(uuid.uuid4())
    qr_data = {
        "type": "smartpay_token",
        "id": qr_id,
        "token": tx["token"],
        "provider_code": tx["provider_code"],
        "account_number": tx["account_number"],
        "amount": tx["amount"],
        "reference": tx.get("reference"),
        "created_at": datetime.now(timezone.utc).isoformat()
    }
    
    # Store QR code reference
    await db.qr_codes.insert_one({
        **qr_data,
        "transaction_id": request.transaction_id,
        "user_id": current_user["id"],
        "scan_count": 0
    })
    
    return {
        "success": True,
        "qr_id": qr_id,
        "qr_url": f"/api/qr/image/{qr_id}",
        "token": tx["token"]
    }

@router.post("/scan")
async def scan_qr_code(
    qr_data: str,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Process scanned QR code data"""
    try:
        data = json.loads(qr_data)
    except:
        # Try to parse as meter number format
        # Common formats: "METER:04123456789:ESCOM_PREPAID"
        if qr_data.startswith("METER:"):
            parts = qr_data.split(":")
            if len(parts) >= 2:
                return {
                    "type": "meter",
                    "account_number": parts[1],
                    "provider_code": parts[2] if len(parts) > 2 else None
                }
        
        raise HTTPException(status_code=400, detail="Invalid QR code format")
    
    qr_type = data.get("type", "unknown")
    
    if qr_type == "smartpay_payment":
        return {
            "type": "payment",
            "provider_code": data.get("provider_code"),
            "account_number": data.get("account_number"),
            "amount": data.get("amount"),
            "description": data.get("description")
        }
    elif qr_type == "smartpay_token":
        return {
            "type": "token",
            "token": data.get("token"),
            "provider_code": data.get("provider_code"),
            "account_number": data.get("account_number"),
            "amount": data.get("amount")
        }
    elif qr_type == "meter":
        return {
            "type": "meter",
            "account_number": data.get("account_number") or data.get("meter_number"),
            "provider_code": data.get("provider_code")
        }
    else:
        return {
            "type": "unknown",
            "data": data
        }

@router.get("/my-codes")
async def get_my_qr_codes(
    limit: int = 20,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Get user's generated QR codes"""
    qr_codes = await db.qr_codes.find(
        {"user_id": current_user["id"]},
        {"_id": 0}
    ).sort("created_at", -1).limit(limit).to_list(limit)
    
    return qr_codes

@router.delete("/{qr_id}")
async def delete_qr_code(
    qr_id: str,
    current_user: dict = Depends(lambda: get_current_user)
):
    """Delete a QR code"""
    result = await db.qr_codes.delete_one({
        "id": qr_id,
        "user_id": current_user["id"]
    })
    
    if result.deleted_count == 0:
        raise HTTPException(status_code=404, detail="QR code not found")
    
    return {"success": True}

# Meter QR format generator for providers
@router.get("/meter-format/{provider_code}/{account_number}")
async def get_meter_qr_format(provider_code: str, account_number: str):
    """Generate a standard meter QR code (for utility providers to use)"""
    qr_data = json.dumps({
        "type": "meter",
        "provider_code": provider_code,
        "account_number": account_number
    })
    
    return {
        "qr_data": qr_data,
        "simple_format": f"METER:{account_number}:{provider_code}",
        "qr_url": f"/api/qr/meter/{provider_code}/{account_number}"
    }

@router.get("/meter/{provider_code}/{account_number}")
async def get_meter_qr_image(provider_code: str, account_number: str, size: int = 300):
    """Get QR code image for a meter"""
    qr_content = json.dumps({
        "type": "meter",
        "provider_code": provider_code,
        "account_number": account_number
    })
    
    qr_bytes = generate_qr_code(qr_content, size)
    
    if qr_bytes.startswith(b'<?xml'):
        media_type = "image/svg+xml"
    else:
        media_type = "image/png"
    
    return Response(content=qr_bytes, media_type=media_type)
