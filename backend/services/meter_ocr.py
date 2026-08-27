"""
Meter display OCR — extract prepaid balance and cumulative reading from photos.

Pipeline:
1. Optional client-supplied text (ML Kit / manual paste)
2. Google Gemini Vision when GOOGLE_API_KEY is set
3. Regex parser over extracted text
"""
from __future__ import annotations

import asyncio
import os
import json
import logging
import re
from io import BytesIO
from typing import Any, Optional

from PIL import Image, UnidentifiedImageError

from utils.config import DEMO_MODE, GOOGLE_API_KEY

logger = logging.getLogger(__name__)

try:
    from pillow_heif import register_heif_opener

    register_heif_opener()
except Exception:
    logger.warning("pillow-heif unavailable — iPhone HEIC photos cannot be decoded")

# Prepaid ESCOM/LWB displays typically show remaining units as a 2-decimal
# number well below a cumulative register (e.g. 160.28, not 12450).
PREPAID_DISPLAY_MAX = 2000.0
_HEIF_BRANDS = {b"heic", b"heix", b"hevc", b"hevx", b"heim", b"heis", b"hevm", b"hevs", b"mif1", b"msf1"}
_IMAGE_EXTENSIONS = (".heic", ".heif", ".jpg", ".jpeg", ".png", ".webp", ".gif", ".bmp")


class MeterImageError(Exception):
    """The upload is not a decodable meter photo."""

# Hard ceiling on the Gemini Vision call. Without this, a slow/hanging model
# response blocks forever and the "Scan meter photo" button spins
# indefinitely — this bounds it so the request always resolves.
GEMINI_TIMEOUT_SECONDS = 20
# Overall ceiling for the whole extract pipeline (image prep + Gemini),
# enforced as a last-resort safety net around the request handler.
OCR_TOTAL_TIMEOUT_SECONDS = 25

BALANCE_PATTERNS = (
    r"(?:remaining|balance|credit|units?\s*left|available|prepaid)[:\s]*([\d]+(?:[.,]\d+)?)",
    r"([\d]+(?:[.,]\d+)?)\s*(?:kwh|units?)\s*(?:remaining|left|balance|credit)",
    r"(?:bal|rem)[:\s.]*([\d]+(?:[.,]\d+)?)",
)

READING_PATTERNS = (
    r"(?:total|cum(?:ulative)?|reading|consumption|energy\s*used)[:\s]*([\d]+(?:[.,]\d+)?)",
    r"([\d]+(?:[.,]\d+)?)\s*kwh\s*(?:total|used|cumulative)",
    r"(?:kwh|units?)[:\s]*([\d]+(?:[.,]\d+)?)",
)


def _normalize_number(raw: str) -> Optional[float]:
    if not raw:
        return None
    cleaned = raw.strip().replace(",", ".")
    try:
        value = float(cleaned)
        return value if value >= 0 else None
    except (TypeError, ValueError):
        return None


def _first_match(patterns: tuple[str, ...], text: str) -> Optional[float]:
    for pattern in patterns:
        match = re.search(pattern, text, re.I)
        if match:
            value = _normalize_number(match.group(1))
            if value is not None:
                return value
    return None


def _all_numbers(text: str) -> list[float]:
    values: list[float] = []
    for raw in re.findall(r"\d+(?:[.,]\d+)?", text):
        value = _normalize_number(raw)
        if value is not None:
            values.append(value)
    return values


def parse_meter_display_text(text: str) -> dict[str, Any]:
    """Parse OCR text into meter fields with a simple confidence score."""
    normalized = (text or "").replace("\n", " ").strip()
    result: dict[str, Any] = {
        "current_reading": None,
        "balance_units": None,
        "confidence": 0.0,
        "raw_text": normalized,
    }
    if not normalized:
        return result

    balance = _first_match(BALANCE_PATTERNS, normalized)
    reading = _first_match(READING_PATTERNS, normalized)

    numbers = _all_numbers(normalized)
    if balance is None and numbers:
        # Smallest plausible prepaid balance among detected numbers
        small = [n for n in numbers if 0 < n <= PREPAID_DISPLAY_MAX]
        if small:
            balance = min(small)
    if reading is None and numbers:
        large = [n for n in numbers if n > (balance or 0)]
        if large:
            reading = max(large)
        elif len(numbers) >= 2:
            reading = max(numbers)
            if balance is None:
                balance = min(numbers)

    # A single prepaid-style number (160.28) is remaining units, not kWh total.
    # Expose it on both fields so the confirm form is pre-filled.
    if balance is not None and reading is None:
        reading = balance
    elif reading is not None and balance is None and 0 < reading <= PREPAID_DISPLAY_MAX:
        balance = reading

    hits = sum(1 for v in (balance, reading) if v is not None)
    result["balance_units"] = balance
    result["current_reading"] = reading
    result["confidence"] = round(0.45 * hits + (0.1 if hits == 2 else 0), 2)
    return result


def _is_heif(data: bytes) -> bool:
    return len(data) >= 12 and data[4:8] == b"ftyp" and data[8:12] in _HEIF_BRANDS


def looks_like_image(data: bytes, content_type: Optional[str] = None, filename: Optional[str] = None) -> bool:
    """True if the upload is an image, including iPhone HEIC with a missing MIME type."""
    ct = (content_type or "").lower().split(";")[0].strip()
    if ct.startswith("image/"):
        return True
    name = (filename or "").lower()
    if name.endswith(_IMAGE_EXTENSIONS):
        return True
    if len(data) < 12:
        return False
    if data[:3] == b"\xff\xd8\xff":
        return True
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        return True
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return True
    if data[4:8] == b"ftyp":
        return True
    return False


def _prepare_image(image_bytes: bytes) -> tuple[bytes, str]:
    """Resize large photos (JPEG/PNG/HEIC/HEIF/WebP) and return JPEG bytes."""
    try:
        img = Image.open(BytesIO(image_bytes))
        img = img.convert("RGB")
    except (UnidentifiedImageError, OSError, ValueError) as exc:
        if _is_heif(image_bytes):
            raise MeterImageError(
                "Could not read this iPhone photo (HEIC). Try the scan again, or save the image as JPEG."
            ) from exc
        raise MeterImageError(
            "Could not read that photo. Use a JPEG, PNG, or HEIC image of the meter display."
        ) from exc
    max_side = 1600
    if max(img.size) > max_side:
        img.thumbnail((max_side, max_side), Image.Resampling.LANCZOS)
    out = BytesIO()
    img.save(out, format="JPEG", quality=85)
    return out.getvalue(), "image/jpeg"


def _extract_text_with_gemini_sync(image_bytes: bytes) -> Optional[str]:
    """Blocking Gemini Vision call — always run via a thread, never awaited directly."""
    import google.generativeai as genai

    genai.configure(api_key=GOOGLE_API_KEY)
    # New AI Studio accounts reject older flash models (404). Allow override via env.
    model_name = (os.environ.get("GEMINI_MODEL") or "gemini-3.6-flash").strip()
    model = genai.GenerativeModel(model_name)
    jpeg_bytes, mime = _prepare_image(image_bytes)
    prompt = (
        "Read this utility meter display. Return ONLY valid JSON with keys: "
        "raw_text (all visible text), current_reading (cumulative kWh if a separate "
        "total/register is shown), balance_units (prepaid units remaining). "
        "Malawi prepaid meters usually show remaining units as a 2-decimal number "
        "(e.g. 160.28 or 128.95) — that value is balance_units, not current_reading. "
        "Use null when unknown."
    )
    response = model.generate_content(
        [prompt, {"mime_type": mime, "data": jpeg_bytes}],
        generation_config={"response_mime_type": "application/json"},
        # Belt-and-suspenders: also bound the underlying HTTP/gRPC call itself.
        request_options={"timeout": GEMINI_TIMEOUT_SECONDS},
    )
    text = (response.text or "").strip()
    return text or None


async def extract_text_with_gemini(image_bytes: bytes) -> Optional[str]:
    if not GOOGLE_API_KEY:
        return None
    try:
        # `generate_content` is a blocking network call. Running it directly
        # inside this coroutine (as before) would freeze the entire asyncio
        # event loop — every other request on this worker — for as long as
        # Gemini takes to respond, which is what made the scan look "stuck
        # forever". Offload to a worker thread and enforce a hard timeout so
        # the request always completes one way or another.
        return await asyncio.wait_for(
            asyncio.to_thread(_extract_text_with_gemini_sync, image_bytes),
            timeout=GEMINI_TIMEOUT_SECONDS + 5,
        )
    except asyncio.TimeoutError:
        logger.warning("Gemini meter OCR timed out after %ss", GEMINI_TIMEOUT_SECONDS)
    except MeterImageError:
        raise
    except Exception:
        logger.exception("Gemini meter OCR failed")
    return None


def _parse_gemini_json(text: str) -> dict[str, Any]:
    try:
        data = json.loads(text)
        if isinstance(data, dict):
            return {
                "current_reading": _normalize_number(str(data.get("current_reading") or ""))
                if data.get("current_reading") is not None
                else None,
                "balance_units": _normalize_number(str(data.get("balance_units") or ""))
                if data.get("balance_units") is not None
                else None,
                "raw_text": str(data.get("raw_text") or text),
                "confidence": 0.9,
            }
    except json.JSONDecodeError:
        pass
    return parse_meter_display_text(text)


async def extract_meter_from_image(
    image_bytes: bytes,
    extracted_text: Optional[str] = None,
) -> dict[str, Any]:
    """Run OCR on a meter photo and return parsed fields for user confirmation."""
    if extracted_text:
        parsed = parse_meter_display_text(extracted_text)
        parsed["method"] = "client_text"
        if parsed["current_reading"] is not None or parsed["balance_units"] is not None:
            return {"success": True, "detected": parsed, "requires_confirmation": True}

    try:
        gemini_text = await asyncio.wait_for(
            extract_text_with_gemini(image_bytes), timeout=OCR_TOTAL_TIMEOUT_SECONDS
        )
    except MeterImageError as exc:
        return {"success": False, "message": str(exc), "requires_confirmation": False}
    except asyncio.TimeoutError:
        logger.warning("Meter OCR pipeline timed out after %ss", OCR_TOTAL_TIMEOUT_SECONDS)
        gemini_text = None

    if gemini_text:
        detected = _parse_gemini_json(gemini_text)
        detected["method"] = "gemini"
        if detected.get("current_reading") is not None or detected.get("balance_units") is not None:
            return {"success": True, "detected": detected, "requires_confirmation": True}

    if DEMO_MODE:
        detected = {
            "current_reading": 1234.5,
            "balance_units": 48.2,
            "confidence": 0.5,
            "raw_text": "DEMO: remaining 48.2 kWh, total 1234.5 kWh",
            "method": "demo",
        }
        return {"success": True, "detected": detected, "requires_confirmation": True}

    return {
        "success": False,
        "message": (
            "Could not read the meter display. Enter the readings manually, "
            "or try a clearer, well-lit photo of the screen."
        ),
        "requires_confirmation": True,
        "detected": {
            "current_reading": None,
            "balance_units": None,
            "confidence": 0.0,
            "raw_text": (extracted_text or "").strip(),
            "method": "manual",
        },
    }
