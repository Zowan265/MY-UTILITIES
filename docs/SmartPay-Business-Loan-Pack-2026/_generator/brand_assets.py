#!/usr/bin/env python3
"""Render official SmartPay logo variants from the product lightning-bolt mark."""
from __future__ import annotations

import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[1]
LOGOS = ROOT / "logos"
FONTS = Path(__file__).resolve().parent / "fonts"

MINT = (153, 225, 217, 255)       # #99E1D9
TEAL = (34, 109, 100, 255)        # #226D64
DEEP = (15, 46, 43, 255)          # #0F2E2B
INK = (15, 46, 43, 255)
WHITE = (255, 255, 255, 255)
MUTED = (91, 113, 110, 255)
OFFWHITE = (245, 249, 249, 255)
PAPER = (255, 255, 255, 255)

# Official bolt path on 512 canvas (from flutter/assets/images/img_app_logo.svg)
BOLT = [
    (296.96, 81.92),
    (153.6, 266.24),
    (235.52, 266.24),
    (204.8, 430.08),
    (358.4, 235.52),
    (276.48, 235.52),
]


def _font(name: str, size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONTS / name), size)


def _rounded_mask(size: int, radius: int) -> Image.Image:
    mask = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle((0, 0, size - 1, size - 1), radius=radius, fill=255)
    return mask


def _scale_bolt(box: int, pad: float = 0.18) -> list[tuple[float, float]]:
    xs = [p[0] for p in BOLT]
    ys = [p[1] for p in BOLT]
    minx, maxx, miny, maxy = min(xs), max(xs), min(ys), max(ys)
    bw, bh = maxx - minx, maxy - miny
    inner = box * (1 - 2 * pad)
    scale = inner / max(bw, bh)
    ox = (box - bw * scale) / 2 - minx * scale
    oy = (box - bh * scale) / 2 - miny * scale
    return [(x * scale + ox, y * scale + oy) for x, y in BOLT]


def draw_icon(size: int, bg, bolt_color, radius_ratio: float = 0.22) -> Image.Image:
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    layer = Image.new("RGBA", (size, size), bg)
    mask = _rounded_mask(size, int(size * radius_ratio))
    img.paste(layer, (0, 0), mask)
    d = ImageDraw.Draw(img)
    d.polygon(_scale_bolt(size), fill=bolt_color)
    return img


def _text_size(draw: ImageDraw.ImageDraw, text: str, font) -> tuple[int, int]:
    b = draw.textbbox((0, 0), text, font=font)
    return b[2] - b[0], b[3] - b[1]


def lockup(bg, icon_bg, bolt, word_color, sub_color, width=2400, height=720, icon=420) -> Image.Image:
    img = Image.new("RGBA", (width, height), bg)
    ic = draw_icon(icon, icon_bg, bolt)
    y = (height - icon) // 2
    x = 80
    img.alpha_composite(ic, (x, y))
    d = ImageDraw.Draw(img)
    word = _font("PlusJakartaSans-ExtraBold.ttf", 168)
    sub = _font("PlusJakartaSans-SemiBold.ttf", 42)
    tx = x + icon + 56
    tw, th = _text_size(d, "SmartPay", word)
    sw, sh = _text_size(d, "UTILITIES", sub)
    total_h = th + 18 + sh
    ty = (height - total_h) // 2 - 8
    d.text((tx, ty), "SmartPay", font=word, fill=word_color)
    tracking = "U  T  I  L  I  T  I  E  S"
    d.text((tx + 4, ty + th + 10), tracking, font=sub, fill=sub_color)
    return img


def stacked(bg, icon_bg, bolt, word_color, sub_color, size=1400) -> Image.Image:
    img = Image.new("RGBA", (size, size), bg)
    icon = 520
    ic = draw_icon(icon, icon_bg, bolt)
    img.alpha_composite(ic, ((size - icon) // 2, 160))
    d = ImageDraw.Draw(img)
    word = _font("PlusJakartaSans-ExtraBold.ttf", 128)
    sub = _font("PlusJakartaSans-SemiBold.ttf", 36)
    tw, th = _text_size(d, "SmartPay", word)
    d.text(((size - tw) // 2, 160 + icon + 48), "SmartPay", font=word, fill=word_color)
    sw, sh = _text_size(d, "U  T  I  L  I  T  I  E  S", sub)
    d.text(((size - sw) // 2, 160 + icon + 48 + th + 8), "U  T  I  L  I  T  I  E  S", font=sub, fill=sub_color)
    return img


def header_bar(width=2400, height=280) -> Image.Image:
    img = Image.new("RGBA", (width, height), OFFWHITE)
    d = ImageDraw.Draw(img)
    d.rectangle((0, 0, width, 14), fill=MINT)
    d.rectangle((0, height - 8, width, height), fill=TEAL)
    ic = draw_icon(168, MINT, DEEP)
    img.alpha_composite(ic, (48, (height - 168) // 2))
    word = _font("PlusJakartaSans-ExtraBold.ttf", 72)
    sub = _font("PlusJakartaSans-Medium.ttf", 22)
    d.text((48 + 168 + 28, 68), "SmartPay", font=word, fill=DEEP)
    d.text((48 + 168 + 32, 148), "UTILITIES LIMITED  ·  COY-Q4AFLVD  ·  LILONGWE", font=sub, fill=MUTED)
    right = _font("PlusJakartaSans-SemiBold.ttf", 22)
    label = "CONFIDENTIAL  ·  LOAN PACK 2026"
    lw, _ = _text_size(d, label, right)
    d.text((width - lw - 56, (height - 22) // 2), label, font=right, fill=TEAL)
    return img


def wordmark(bg=PAPER, color=DEEP, width=1600, height=360) -> Image.Image:
    img = Image.new("RGBA", (width, height), bg)
    d = ImageDraw.Draw(img)
    word = _font("PlusJakartaSans-ExtraBold.ttf", 140)
    tw, th = _text_size(d, "SmartPay", word)
    d.text(((width - tw) // 2, (height - th) // 2 - 10), "SmartPay", font=word, fill=color)
    return img


def save_svg(path: Path) -> None:
    path.write_text(
        """<?xml version="1.0" encoding="UTF-8"?>
<svg width="512" height="512" viewBox="0 0 512 512" fill="none" xmlns="http://www.w3.org/2000/svg">
  <rect width="512" height="512" rx="112" fill="#99E1D9"/>
  <path d="M296.96 81.92L153.6 266.24H235.52L204.8 430.08L358.4 235.52H276.48L296.96 81.92Z" fill="#0F2E2B"/>
</svg>
""",
        encoding="utf-8",
    )


def main() -> None:
    LOGOS.mkdir(parents=True, exist_ok=True)
    variants = {
        "smartpay-icon-1024.png": draw_icon(1024, MINT, DEEP),
        "smartpay-icon-512.png": draw_icon(512, MINT, DEEP),
        "smartpay-icon-256.png": draw_icon(256, MINT, DEEP),
        "smartpay-icon-dark-1024.png": draw_icon(1024, DEEP, MINT),
        "smartpay-icon-on-white.png": draw_icon(1024, MINT, DEEP),
        "smartpay-lockup-light.png": lockup(PAPER, MINT, DEEP, DEEP, MUTED),
        "smartpay-lockup-dark.png": lockup(DEEP, MINT, DEEP, MINT, WHITE),
        "smartpay-lockup-mint.png": lockup(MINT, DEEP, MINT, DEEP, TEAL),
        "smartpay-stacked-light.png": stacked(PAPER, MINT, DEEP, DEEP, MUTED),
        "smartpay-stacked-dark.png": stacked(DEEP, MINT, DEEP, MINT, WHITE),
        "smartpay-header.png": header_bar(),
        "smartpay-wordmark.png": wordmark(),
        "smartpay-wordmark-mint.png": wordmark(bg=DEEP, color=MINT),
        "smartpay-favicon.png": draw_icon(192, MINT, DEEP, 0.28),
    }
    for name, im in variants.items():
        out = LOGOS / name
        rgb = Image.new("RGB", im.size, (255, 255, 255))
        rgb.paste(im, mask=im.split()[-1] if im.mode == "RGBA" else None)
        # Keep transparency for icons used on covers
        if "icon" in name or "lockup" in name or "stacked" in name or "header" in name or "wordmark" in name or "favicon" in name:
            im.save(out, "PNG")
        else:
            rgb.save(out, "PNG")
        print("wrote", out)
    save_svg(LOGOS / "smartpay-logo.svg")
    print("wrote", LOGOS / "smartpay-logo.svg")


if __name__ == "__main__":
    main()
