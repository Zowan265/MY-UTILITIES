"""
Real-Time Meter Monitoring Routes

Live behaviour comes from services.meter_engine: readings and recharges are
stored as events, and balances are projected forward continuously so clients
can poll ``/monitoring/meters/live`` for an always-fresh view.
"""
import logging
from datetime import datetime, timezone, timedelta
from typing import Optional
from fastapi import APIRouter, HTTPException, Depends, Body, UploadFile, File, Form
from pydantic import BaseModel

from models.schemas import MeterReading, MeterAlert
from utils.database import db
from utils.auth import get_current_user
from services.meter_engine import (
    ReadingConflict,
    ReadingRejected,
    clean_area,
    record_reading,
    save_meter_area,
    get_live_snapshot,
    get_latest_meters,
    project_live,
    resolve_meter_mode,
)
from services.meter_ocr import extract_meter_from_image, looks_like_image, parse_meter_display_text
from services.escom_sms import (
    EscomSmsParseError,
    UnknownMeterError,
    import_escom_token_sms,
    import_escom_token_sms_batch,
)

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/monitoring", tags=["Monitoring"])


class MeterIdentity(BaseModel):
    meter_number: str
    provider_code: str
    area: Optional[str] = None


class ReadingCreate(BaseModel):
    provider_code: str
    current_reading: Optional[float] = None
    balance_units: Optional[float] = None
    balance_amount: Optional[float] = None
    # Set after the client has shown a flagged reading and the user confirms it.
    acknowledge_anomaly: bool = False
    area: Optional[str] = None


class MeterAreaUpdate(BaseModel):
    provider_code: str
    area: Optional[str] = None


def _optional_area(value: Optional[str]) -> Optional[str]:
    try:
        return clean_area(value)
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc


def _reading_http_error(exc: Exception) -> HTTPException:
    if isinstance(exc, ReadingRejected):
        return HTTPException(
            status_code=422,
            detail={
                "message": str(exc),
                "code": exc.code,
                "can_override": exc.can_override,
            },
        )
    return HTTPException(status_code=409, detail=str(exc))


class AlertCreate(BaseModel):
    meter_number: str
    alert_type: str
    threshold: float


class OcrTextParse(BaseModel):
    text: str


class EscomSmsImport(BaseModel):
    text: str


class EscomSmsBatchImport(BaseModel):
    messages: list[str]


@router.get("/meters")
async def get_monitored_meters(current_user: dict = Depends(get_current_user)):
    """Get all meters being monitored by the user"""
    return await get_latest_meters(current_user["id"])


@router.get("/meters/live")
async def get_live_meters(current_user: dict = Depends(get_current_user)):
    """Live projected state of all monitored meters.

    Balances decay in real time based on each meter's consumption rate, and
    low-balance/high-usage alerts are re-evaluated on every call — this is the
    endpoint clients should poll for live updates.
    """
    return await get_live_snapshot(current_user["id"])


@router.post("/meters/add")
async def add_meter_for_monitoring(
    payload: Optional[MeterIdentity] = Body(None),
    meter_number: Optional[str] = None,
    provider_code: Optional[str] = None,
    area: Optional[str] = None,
    current_user: dict = Depends(get_current_user),
):
    """Add a meter for real-time monitoring (accepts JSON body or query params)"""
    meter_number = (payload.meter_number if payload else meter_number)
    provider_code = (payload.provider_code if payload else provider_code)
    area = _optional_area(payload.area if payload and payload.area else area)
    if not meter_number or not provider_code:
        raise HTTPException(status_code=422, detail="meter_number and provider_code are required")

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
        balance_amount=0,
        meter_mode=resolve_meter_mode(provider_code),
        area=area,
    )

    stored = reading.model_dump()
    stored.pop("sms_token", None)
    stored.pop("sms_purchase_date", None)
    if not stored.get("area"):
        stored.pop("area", None)
    await db.meter_readings.insert_one(stored)

    return {"success": True, "message": "Meter added for monitoring", "meter": stored}


@router.put("/meters/{meter_number}/area")
async def set_meter_area(
    meter_number: str,
    payload: MeterAreaUpdate,
    current_user: dict = Depends(get_current_user),
):
    """Set or clear this meter's load-shedding area.

    The choice is stored on the meter, not only on the latest reading, so a
    clear is not undone by an older event that still has an area.
    """
    area = _optional_area(payload.area)
    latest = await db.meter_readings.find_one(
        {
            "user_id": current_user["id"],
            "meter_number": meter_number,
            "provider_code": payload.provider_code,
        },
        {"_id": 0},
        sort=[("reading_date", -1)],
    )
    if not latest:
        raise HTTPException(status_code=404, detail="Meter not found")
    await save_meter_area(current_user["id"], meter_number, payload.provider_code, area)
    if area:
        await db.meter_readings.update_one({"id": latest["id"]}, {"$set": {"area": area}})
    else:
        await db.meter_readings.update_one({"id": latest["id"]}, {"$unset": {"area": ""}})
    return {"success": True, "meter_number": meter_number, "provider_code": payload.provider_code, "area": area}


@router.post("/meters/{meter_number}/reading")
async def update_meter_reading(
    meter_number: str,
    payload: Optional[ReadingCreate] = Body(None),
    provider_code: Optional[str] = None,
    current_reading: Optional[float] = None,
    balance_units: Optional[float] = None,
    balance_amount: Optional[float] = None,
    area: Optional[str] = None,
    current_user: dict = Depends(get_current_user),
):
    """Record a meter reading (accepts JSON body or query params)"""
    if payload:
        provider_code = payload.provider_code
        current_reading = payload.current_reading
        balance_units = payload.balance_units
        balance_amount = payload.balance_amount
        area = payload.area
    area = _optional_area(area)
    if not provider_code or (current_reading is None and balance_units is None):
        raise HTTPException(status_code=422, detail="provider_code and a reading or balance are required")

    try:
        reading = await record_reading(
            user_id=current_user["id"],
            meter_number=meter_number,
            provider_code=provider_code,
            current_reading=current_reading,
            balance_units=balance_units,
            balance_amount=balance_amount,
            source="manual",
            acknowledge_anomaly=bool(payload.acknowledge_anomaly) if payload else False,
            area=area,
        )
    except (ReadingConflict, ReadingRejected) as exc:
        raise _reading_http_error(exc) from exc
    return {"success": True, "reading": reading, "live": await project_live(reading)}


@router.post("/ocr/parse")
async def parse_ocr_text(
    payload: OcrTextParse,
    current_user: dict = Depends(get_current_user),
):
    """Parse client-side OCR text (ML Kit / Tesseract) into meter fields."""
    detected = parse_meter_display_text(payload.text)
    detected["method"] = "client_text"
    return {
        "success": detected["current_reading"] is not None or detected["balance_units"] is not None,
        "detected": detected,
        "requires_confirmation": True,
    }


@router.post("/meters/{meter_number}/ocr")
async def scan_meter_photo(
    meter_number: str,
    provider_code: str = Form(...),
    file: UploadFile = File(...),
    extracted_text: Optional[str] = Form(None),
    current_user: dict = Depends(get_current_user),
):
    """Scan a meter photo and return detected readings for confirmation."""
    image_bytes = await file.read()
    if len(image_bytes) > int(3.5 * 1024 * 1024):
        raise HTTPException(status_code=413, detail="Image must be under 3.5 MB")

    logger.info(
        "Meter OCR upload meter=%s content_type=%s filename=%s bytes=%s",
        meter_number,
        file.content_type,
        file.filename,
        len(image_bytes),
    )
    if not looks_like_image(image_bytes, file.content_type, file.filename):
        raise HTTPException(status_code=400, detail="Upload a photo of the meter display")

    result = await extract_meter_from_image(image_bytes, extracted_text=extracted_text)
    # Always return a confirmation payload — even when OCR cannot read values —
    # so the client can open the manual entry form instead of only showing an error.
    if not result.get("success") and not result.get("requires_confirmation"):
        raise HTTPException(status_code=422, detail=result.get("message", "OCR failed"))

    return {
        **result,
        "meter_number": meter_number,
        "provider_code": provider_code,
        "ocr_message": None if result.get("success") else result.get("message"),
    }


@router.post("/meters/{meter_number}/reading/confirm")
async def confirm_meter_reading(
    meter_number: str,
    payload: ReadingCreate,
    current_user: dict = Depends(get_current_user),
):
    """Save a confirmed reading (manual or after OCR review)."""
    if payload.current_reading is None and payload.balance_units is None:
        raise HTTPException(status_code=422, detail="Enter a cumulative reading or a prepaid balance")
    try:
        reading = await record_reading(
            user_id=current_user["id"],
            meter_number=meter_number,
            provider_code=payload.provider_code,
            current_reading=payload.current_reading,
            balance_units=payload.balance_units,
            balance_amount=payload.balance_amount,
            source="ocr",
            acknowledge_anomaly=payload.acknowledge_anomaly,
            area=_optional_area(payload.area),
        )
    except (ReadingConflict, ReadingRejected) as exc:
        raise _reading_http_error(exc) from exc
    return {"success": True, "reading": reading, "live": await project_live(reading)}


@router.post("/escom/sms")
async def import_escom_sms(
    payload: EscomSmsImport,
    current_user: dict = Depends(get_current_user),
):
    """Credit an ESCOM prepaid meter from a pasted token-purchase SMS.

    The meter number in the text must already be saved or monitored by this
    user. The same token on the same purchase date is stored once.
    """
    try:
        return await import_escom_token_sms(current_user["id"], payload.text)
    except EscomSmsParseError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    except UnknownMeterError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc


@router.post("/escom/sms/batch")
async def import_escom_sms_batch(
    payload: EscomSmsBatchImport,
    current_user: dict = Depends(get_current_user),
):
    """Import several pasted ESCOM token texts. Each message is judged on its own."""
    try:
        return await import_escom_token_sms_batch(current_user["id"], payload.messages)
    except EscomSmsParseError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc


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
    payload: Optional[AlertCreate] = Body(None),
    meter_number: Optional[str] = None,
    alert_type: Optional[str] = None,
    threshold: Optional[float] = None,
    current_user: dict = Depends(get_current_user),
):
    """Create a meter alert (accepts JSON body or query params)"""
    if payload:
        meter_number = payload.meter_number
        alert_type = payload.alert_type
        threshold = payload.threshold
    if not meter_number or not alert_type or threshold is None:
        raise HTTPException(status_code=422, detail="meter_number, alert_type and threshold are required")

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
    """Get comprehensive monitoring dashboard with live projections"""
    snapshot = await get_live_snapshot(current_user["id"], evaluate_alerts=False)

    alerts = await db.meter_alerts.find(
        {"user_id": current_user["id"], "is_active": True},
        {"_id": 0}
    ).to_list(50)

    return {
        "meters": snapshot["meters"],
        "alerts": alerts,
        "summary": {
            **snapshot["summary"],
            "active_alerts": len(alerts),
        },
        "generated_at": snapshot["generated_at"],
    }
