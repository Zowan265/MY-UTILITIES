"""
QR Code Routes - Generate and scan QR codes for payments
"""
from fastapi import APIRouter, HTTPException, Depends
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from fastapi.responses import Response
from pydantic import BaseModel
from typing import Optional
from datetime import datetime, timezone
import uuid
import json
import os
from motor.motor_asyncio import AsyncIOMotorClient
from jose import jwt, JWTError

router = APIRouter(prefix="/qr", tags=["QR Codes"])

mongo_url = os.environ.get('MONGO_URL', 'mongodb://localhost:27017')
client = AsyncIOMotorClient(mongo_url)
db = client[os.environ.get('DB_NAME', 'test_database')]

JWT_SECRET = os.environ.get('JWT_SECRET', 'myutilities_secret_key_2024')
JWT_ALGORITHM = "HS256"
security = HTTPBearer(auto_error=False)

class QRPaymentRequest(BaseModel):
    provider_code: str
    account_number: str
    amount: Optional[float] = None
    description: Optional[str] = None

class QRTokenShare(BaseModel):
    transaction_id: str

class QRScanRequest(BaseModel):
    qr_data: str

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
        return user
    except JWTError:
        raise HTTPException(status_code=401, detail="Invalid token")

def generate_qr_code(data: str, size: int = 200) -> bytes:
    """Generate QR code as PNG bytes"""
    try:
        import qrcode
        from io import BytesIO
        qr = qrcode.QRCode(version=1, error_correction=qrcode.constants.ERROR_CORRECT_L, box_size=10, border=4)
        qr.add_data(data)
        qr.make(fit=True)
        img = qr.make_image(fill_color="black", back_color="white")
        buffer = BytesIO()
        img.save(buffer, format='PNG')
        return buffer.getvalue()
    except ImportError:
        # SVG fallback
        svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}"><rect width="100%" height="100%" fill="white"/><text x="50%" y="50%" text-anchor="middle" font-size="12">QR Code</text></svg>'
        return svg.encode()

@router.post("/generate/payment")
async def generate_payment_qr(request: QRPaymentRequest, current_user: dict = Depends(get_current_user)):
    """Generate QR code for receiving payment"""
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
    await db.qr_codes.insert_one({**qr_data, "scan_count": 0, "user_id": current_user["id"]})
    return {"success": True, "qr_id": qr_id, "qr_data": qr_data, "qr_url": f"/api/qr/image/{qr_id}"}

@router.get("/image/{qr_id}")
async def get_qr_image(qr_id: str, size: int = 300):
    """Get QR code image"""
    qr_record = await db.qr_codes.find_one({"id": qr_id}, {"_id": 0})
    if not qr_record:
        raise HTTPException(status_code=404, detail="QR code not found")
    await db.qr_codes.update_one({"id": qr_id}, {"$inc": {"scan_count": 1}})
    qr_content = json.dumps({"type": qr_record.get("type"), "id": qr_id, "provider_code": qr_record.get("provider_code"), "account_number": qr_record.get("account_number"), "amount": qr_record.get("amount"), "token": qr_record.get("token")})
    qr_bytes = generate_qr_code(qr_content, size)
    media_type = "image/svg+xml" if qr_bytes.startswith(b'<') else "image/png"
    return Response(content=qr_bytes, media_type=media_type)

@router.post("/generate/token")
async def generate_token_qr(request: QRTokenShare, current_user: dict = Depends(get_current_user)):
    """Generate QR code to share a token"""
    tx = await db.transactions.find_one({"id": request.transaction_id, "user_id": current_user["id"], "status": "success"}, {"_id": 0})
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")
    if not tx.get("token"):
        raise HTTPException(status_code=400, detail="Transaction has no token")
    qr_id = str(uuid.uuid4())
    qr_data = {"type": "smartpay_token", "id": qr_id, "token": tx["token"], "provider_code": tx["provider_code"], "account_number": tx["account_number"], "amount": tx["amount"], "reference": tx.get("reference"), "created_at": datetime.now(timezone.utc).isoformat()}
    await db.qr_codes.insert_one({**qr_data, "transaction_id": request.transaction_id, "user_id": current_user["id"], "scan_count": 0})
    return {"success": True, "qr_id": qr_id, "qr_url": f"/api/qr/image/{qr_id}", "token": tx["token"]}

@router.post("/scan")
async def scan_qr_code(request: QRScanRequest, current_user: dict = Depends(get_current_user)):
    """Process scanned QR code data"""
    try:
        data = json.loads(request.qr_data)
    except:
        if request.qr_data.startswith("METER:"):
            parts = request.qr_data.split(":")
            return {"type": "meter", "account_number": parts[1] if len(parts) > 1 else None, "provider_code": parts[2] if len(parts) > 2 else None}
        raise HTTPException(status_code=400, detail="Invalid QR code format")
    qr_type = data.get("type", "unknown")
    if qr_type == "smartpay_payment":
        return {"type": "payment", "provider_code": data.get("provider_code"), "account_number": data.get("account_number"), "amount": data.get("amount"), "description": data.get("description")}
    elif qr_type == "smartpay_token":
        return {"type": "token", "token": data.get("token"), "provider_code": data.get("provider_code"), "account_number": data.get("account_number"), "amount": data.get("amount")}
    return {"type": "unknown", "data": data}

@router.get("/my-codes")
async def get_my_qr_codes(limit: int = 20, current_user: dict = Depends(get_current_user)):
    """Get user's generated QR codes"""
    qr_codes = await db.qr_codes.find({"user_id": current_user["id"]}, {"_id": 0}).sort("created_at", -1).limit(limit).to_list(limit)
    return qr_codes

@router.delete("/{qr_id}")
async def delete_qr_code(qr_id: str, current_user: dict = Depends(get_current_user)):
    """Delete a QR code"""
    result = await db.qr_codes.delete_one({"id": qr_id, "user_id": current_user["id"]})
    if result.deleted_count == 0:
        raise HTTPException(status_code=404, detail="QR code not found")
    return {"success": True}

@router.get("/meter/{provider_code}/{account_number}")
async def get_meter_qr_image(provider_code: str, account_number: str, size: int = 300):
    """Get QR code image for a meter"""
    qr_content = json.dumps({"type": "meter", "provider_code": provider_code, "account_number": account_number})
    qr_bytes = generate_qr_code(qr_content, size)
    media_type = "image/svg+xml" if qr_bytes.startswith(b'<') else "image/png"
    return Response(content=qr_bytes, media_type=media_type)

def init_router(database=None, auth_dependency=None):
    return router
