from io import BytesIO

import pytest
from PIL import Image

from services.meter_ocr import (
    _is_heif,
    _prepare_image,
    looks_like_image,
    parse_meter_display_text,
)


def test_parse_prepaid_only_display():
    parsed = parse_meter_display_text("160.28")
    assert parsed["balance_units"] == pytest.approx(160.28)
    assert parsed["current_reading"] == pytest.approx(160.28)


def test_parse_thursday_reading():
    parsed = parse_meter_display_text("128.95 kWh remaining")
    assert parsed["balance_units"] == pytest.approx(128.95)


def test_unlabeled_numbers_are_not_guessed():
    parsed = parse_meter_display_text("882211 42.10 15000")
    assert parsed["balance_units"] is None
    assert parsed["current_reading"] is None
    assert "882211" in parsed["raw_text"]


def test_heif_magic_bytes():
    header = b"\x00\x00\x00\x18ftypheic" + b"\x00" * 20
    assert _is_heif(header)
    assert looks_like_image(header, content_type="", filename="IMG_1234.HEIC")
    assert looks_like_image(header, content_type="image/heic", filename=None)


def test_rejects_non_image():
    assert not looks_like_image(b"not an image", content_type="application/pdf", filename="a.pdf")


def test_prepare_jpeg_roundtrip():
    buf = BytesIO()
    Image.new("RGB", (32, 24), color=(10, 20, 30)).save(buf, format="JPEG")
    jpeg, mime = _prepare_image(buf.getvalue())
    assert mime == "image/jpeg"
    assert jpeg[:3] == b"\xff\xd8\xff"


def test_prepare_heic_roundtrip():
    pillow_heif = pytest.importorskip("pillow_heif")
    pillow_heif.register_heif_opener()
    buf = BytesIO()
    Image.new("RGB", (32, 24), color=(10, 20, 30)).save(buf, format="HEIF")
    heic = buf.getvalue()
    assert _is_heif(heic) or heic[4:8] == b"ftyp"
    jpeg, mime = _prepare_image(heic)
    assert mime == "image/jpeg"
    assert jpeg[:3] == b"\xff\xd8\xff"
