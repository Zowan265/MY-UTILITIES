#!/usr/bin/env python3
"""Export the teal SmartPay mark into web, Flutter, and store icon sizes."""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
GEN = Path("/Users/silicon/.cursor/projects/Users-silicon-Desktop-MY-UTILITIES/assets")
ICON_SRC = GEN / "smartpay-app-icon-teal.png"
LOCKUP_SRC = GEN / "smartpay-logo-lockup-teal.png"
MINT = (0x99, 0xE1, 0xD9, 255)
DEEP = (0x0F, 0x2E, 0x2B, 255)
TEAL = (0x22, 0x6D, 0x64, 255)
WHITE = (255, 255, 255, 255)


def load_rgb(path: Path) -> Image.Image:
    return Image.open(path).convert("RGBA")


def flatten(im: Image.Image, bg=MINT) -> Image.Image:
    base = Image.new("RGBA", im.size, bg)
    base.alpha_composite(im)
    return base.convert("RGB")


def cover(im: Image.Image, size: int) -> Image.Image:
    im = im.convert("RGBA")
    scale = max(size / im.width, size / im.height)
    resized = im.resize((max(1, round(im.width * scale)), max(1, round(im.height * scale))), Image.Resampling.LANCZOS)
    left = (resized.width - size) // 2
    top = (resized.height - size) // 2
    return resized.crop((left, top, left + size, top + size))


def save_png(im: Image.Image, path: Path, size: int | None = None, bg=MINT) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    out = cover(im, size) if size else im.convert("RGBA")
    flatten(out, bg).save(path, "PNG", optimize=True)


def save_maskable(im: Image.Image, path: Path, size: int) -> None:
    canvas = Image.new("RGBA", (size, size), MINT)
    inner = int(size * 0.72)
    mark = cover(im, inner)
    offset = (size - inner) // 2
    canvas.paste(mark.convert("RGBA"), (offset, offset), mark.convert("RGBA"))
    flatten(canvas, MINT).save(path, "PNG", optimize=True)


def make_og(icon: Image.Image, lockup: Image.Image, path: Path) -> None:
    w, h = 1200, 630
    canvas = Image.new("RGB", (w, h), DEEP[:3])
    overlay = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    draw.ellipse((-200, -180, 520, 520), fill=(0x22, 0x6D, 0x64, 70))
    canvas.paste(Image.alpha_composite(canvas.convert("RGBA"), overlay).convert("RGB"))

    icon_side = 280
    icon_sq = flatten(cover(icon, icon_side), MINT)
    canvas.paste(icon_sq, (80, (h - icon_side) // 2))

    try:
        title_font = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial Bold.ttf", 64)
        sub_font = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial.ttf", 32)
        meta_font = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial.ttf", 24)
    except OSError:
        title_font = sub_font = meta_font = ImageFont.load_default()

    x = 80 + icon_side + 48
    y = 210
    d = ImageDraw.Draw(canvas)
    d.text((x, y), "SmartPay Utilities", font=title_font, fill=MINT[:3])
    d.text((x, y + 84), "Pay bills in seconds", font=sub_font, fill=WHITE[:3])
    d.text((x, y + 140), "Electricity  ·  Water  ·  TV  ·  Tax", font=meta_font, fill=TEAL[:3])
    path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(path, "PNG", optimize=True)
    _ = lockup


def write_svg(path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        """<?xml version="1.0" encoding="UTF-8"?>
<svg width="512" height="512" viewBox="0 0 512 512" fill="none" xmlns="http://www.w3.org/2000/svg">
  <rect width="512" height="512" rx="112" fill="#99E1D9"/>
  <path fill="#226D64" d="M256 72l28 18 32-8 8 32 28 18-18 28 8 32-32 8-18 28-28-18-32 8-8-32-28-18 18-28-8-32 32-8 18-28z"/>
  <circle cx="256" cy="230" r="96" fill="#99E1D9"/>
  <path fill="#FFFFFF" d="M256 128c-56 0-96 40-96 96 0 28 12 52 32 70v18c0 8 6 14 14 14h100c8 0 14-6 14-14v-18c20-18 32-42 32-70 0-56-40-96-96-96z"/>
  <path fill="#0F2E2B" d="M256 168c-6 0-10 4-10 10v18h-16c-6 0-10 4-10 10s4 10 10 10h16v12h-16c-6 0-10 4-10 10s4 10 10 10h16v18c0 6 4 10 10 10s10-4 10-10v-18h16c6 0 10-4 10-10s-4-10-10-10h-16v-12h16c6 0 10-4 10-10s-4-10-10-10h-16v-18c0-6-4-10-10-10z"/>
  <rect x="214" y="332" width="84" height="16" rx="8" fill="#0F2E2B"/>
  <rect x="222" y="354" width="68" height="14" rx="7" fill="#226D64"/>
  <rect x="232" y="374" width="48" height="14" rx="7" fill="#0F2E2B"/>
</svg>
""",
        encoding="utf-8",
    )


def main() -> None:
    icon = load_rgb(ICON_SRC)
    lockup = load_rgb(LOCKUP_SRC)

    flutter_icon = ROOT / "flutter/assets/icon/app_icon.png"
    save_png(icon, flutter_icon, 1024)
    save_png(lockup, ROOT / "flutter/assets/icon/logo_lockup.png", 1024, WHITE)

    brand = ROOT / "frontend/src/assets/brand"
    save_png(icon, brand / "app-icon.png", 512)
    save_png(icon, brand / "logo-mark.png", 512)
    save_png(icon, brand / "logo-profile.png", 512)
    save_png(lockup, brand / "logo-wordmark.png", 1024, WHITE)

    public = ROOT / "frontend/public"
    save_png(icon, public / "favicon-16x16.png", 16)
    save_png(icon, public / "favicon-32x32.png", 32)
    save_png(icon, public / "favicon-48x48.png", 48)
    save_png(icon, public / "apple-touch-icon.png", 180)
    save_png(icon, public / "icon-192.png", 192)
    save_png(icon, public / "icon-512.png", 512)
    save_maskable(icon, public / "maskable-icon-192.png", 192)
    save_maskable(icon, public / "maskable-icon-512.png", 512)
    flatten(cover(icon, 256), MINT).save(
        public / "favicon.ico",
        format="ICO",
        sizes=[(16, 16), (32, 32), (48, 48)],
    )
    make_og(icon, lockup, public / "og-image.png")

    static = ROOT / "static/assets"
    save_png(icon, static / "favicon-32x32.png", 32)
    flatten(cover(icon, 256), MINT).save(
        static / "favicon.ico",
        format="ICO",
        sizes=[(16, 16), (32, 32), (48, 48)],
    )

    android = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    for folder, size in android.items():
        save_png(icon, ROOT / f"flutter/android/app/src/main/res/{folder}/ic_launcher.png", size)

    ios_sizes = {
        "Icon-App-20x20@1x.png": 20,
        "Icon-App-20x20@2x.png": 40,
        "Icon-App-20x20@3x.png": 60,
        "Icon-App-29x29@1x.png": 29,
        "Icon-App-29x29@2x.png": 58,
        "Icon-App-29x29@3x.png": 87,
        "Icon-App-40x40@1x.png": 40,
        "Icon-App-40x40@2x.png": 80,
        "Icon-App-40x40@3x.png": 120,
        "Icon-App-60x60@2x.png": 120,
        "Icon-App-60x60@3x.png": 180,
        "Icon-App-76x76@1x.png": 76,
        "Icon-App-76x76@2x.png": 152,
        "Icon-App-83.5x83.5@2x.png": 167,
        "Icon-App-1024x1024@1x.png": 1024,
    }
    ios_dir = ROOT / "flutter/ios/Runner/Assets.xcassets/AppIcon.appiconset"
    for name, size in ios_sizes.items():
        save_png(icon, ios_dir / name, size, MINT)

    write_svg(ROOT / "flutter/assets/images/img_app_logo.svg")
    write_svg(ROOT / "docs/SmartPay-Business-Loan-Pack-2026/logos/smartpay-logo.svg")

    docs = ROOT / "docs/SmartPay-Business-Loan-Pack-2026/logos"
    save_png(icon, docs / "smartpay-icon-1024.png", 1024)
    save_png(icon, docs / "smartpay-icon-512.png", 512)
    save_png(icon, docs / "smartpay-icon-256.png", 256)
    save_png(icon, docs / "smartpay-favicon.png", 64)
    save_png(icon, docs / "smartpay-icon-on-white.png", 512, WHITE)
    save_png(lockup, docs / "smartpay-lockup-light.png", 1024, WHITE)
    save_png(lockup, docs / "smartpay-stacked-light.png", 1024, WHITE)
    save_png(lockup, docs / "smartpay-wordmark.png", 1024, WHITE)
    save_png(lockup, docs / "smartpay-header.png", 1024, WHITE)

    print("Exported SmartPay teal logo assets")


if __name__ == "__main__":
    main()
