#!/usr/bin/env python3
"""
Generate SmartPay Utilities investor pitch deck with PowerPoint Morph transitions.

Requires: python-pptx
Output: pitch/SmartPay_Utilities_Pitch_Deck.pptx

Morph transitions activate in Microsoft PowerPoint 2016+ / Office 365 when advancing slides.
Shapes with matching names across consecutive slides will morph smoothly.
"""

from __future__ import annotations

from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from team_config import ADVISORS, FOUNDERS, FUNDING_ASK, TRACTION

from pptx import Presentation
from pptx.dml.color import RGBColor
from pptx.enum.shapes import MSO_AUTO_SHAPE_TYPE, MSO_CONNECTOR
from pptx.enum.text import MSO_ANCHOR, PP_ALIGN
from pptx.oxml.ns import qn
from pptx.oxml import parse_xml
from pptx.util import Inches, Pt

# ── Brand palette (from AppTheme) ──────────────────────────────────────────
PRIMARY = RGBColor(0x5B, 0x21, 0xB6)
PRIMARY_LIGHT = RGBColor(0x7C, 0x3A, 0xED)
SECONDARY = RGBColor(0x8B, 0x5C, 0xF6)
BG_LIGHT = RGBColor(0xF5, 0xF3, 0xFF)
DARK = RGBColor(0x1A, 0x1A, 0x2E)
GRAY = RGBColor(0x6B, 0x72, 0x80)
WHITE = RGBColor(0xFF, 0xFF, 0xFF)
ELECTRIC = RGBColor(0xF5, 0x9E, 0x0B)
WATER = RGBColor(0x3B, 0x82, 0xF6)
SUCCESS = RGBColor(0x2D, 0x7A, 0x4F)
ACCENT_GREEN = RGBColor(0x10, 0xB9, 0x81)

SLIDE_W = Inches(13.333)
SLIDE_H = Inches(7.5)
OUTPUT = Path(__file__).resolve().parent / "SmartPay_Utilities_Pitch_Deck.pptx"


def _set_slide_bg(slide, color: RGBColor) -> None:
    fill = slide.background.fill
    fill.solid()
    fill.fore_color.rgb = color


def _add_rect(slide, left, top, width, height, fill, name: str | None = None):
    shape = slide.shapes.add_shape(MSO_AUTO_SHAPE_TYPE.RECTANGLE, left, top, width, height)
    shape.fill.solid()
    shape.fill.fore_color.rgb = fill
    shape.line.fill.background()
    if name:
        shape.name = name
    return shape


def _add_circle(slide, left, top, size, fill, name: str | None = None):
    shape = slide.shapes.add_shape(MSO_AUTO_SHAPE_TYPE.OVAL, left, top, size, size)
    shape.fill.solid()
    shape.fill.fore_color.rgb = fill
    shape.line.fill.background()
    if name:
        shape.name = name
    return shape


def _add_text_box(
    slide,
    left,
    top,
    width,
    height,
    text: str,
    size: int = 18,
    bold: bool = False,
    color: RGBColor = DARK,
    align=PP_ALIGN.LEFT,
    name: str | None = None,
):
    box = slide.shapes.add_textbox(left, top, width, height)
    tf = box.text_frame
    tf.word_wrap = True
    p = tf.paragraphs[0]
    p.text = text
    p.font.size = Pt(size)
    p.font.bold = bold
    p.font.color.rgb = color
    p.alignment = align
    if name:
        box.name = name
    return box


def _add_bullets(slide, left, top, width, height, items: list[str], size=16, color=GRAY):
    box = slide.shapes.add_textbox(left, top, width, height)
    tf = box.text_frame
    tf.word_wrap = True
    for i, item in enumerate(items):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.text = item
        p.font.size = Pt(size)
        p.font.color.rgb = color
        p.space_after = Pt(8)
        p.level = 0
    return box


def _add_accent_bar(slide, name: str = "morph_accent_bar"):
    return _add_rect(slide, Inches(0), Inches(0), Inches(0.12), SLIDE_H, PRIMARY, name=name)


def _add_logo_mark(slide, left, top, size, name: str = "morph_logo"):
    circle = _add_circle(slide, left, top, size, PRIMARY, name=name)
    icon = slide.shapes.add_textbox(left, top + Inches(0.08), size, size)
    icon.name = name + "_icon"
    tf = icon.text_frame
    tf.paragraphs[0].text = "⚡"
    tf.paragraphs[0].font.size = Pt(int(size.inches * 28))
    tf.paragraphs[0].alignment = PP_ALIGN.CENTER
    tf.vertical_anchor = MSO_ANCHOR.MIDDLE
    return circle


def _slide_header(slide, title: str, subtitle: str = "", dark: bool = False):
    title_color = WHITE if dark else DARK
    sub_color = RGBColor(0xD1, 0xD5, 0xDB) if dark else GRAY
    _add_text_box(slide, Inches(0.9), Inches(0.55), Inches(10), Inches(0.9), title, 36, True, title_color, name="morph_title")
    if subtitle:
        _add_text_box(slide, Inches(0.9), Inches(1.35), Inches(10), Inches(0.5), subtitle, 18, False, sub_color, name="morph_subtitle")


def _feature_card(slide, left, top, icon: str, title: str, body: str, accent: RGBColor):
    _add_rect(slide, left, top, Inches(3.5), Inches(2.2), WHITE)
    _add_rect(slide, left, top, Inches(3.5), Inches(0.06), accent)
    _add_text_box(slide, left + Inches(0.25), top + Inches(0.2), Inches(1), Inches(0.6), icon, 28, color=accent)
    _add_text_box(slide, left + Inches(0.25), top + Inches(0.75), Inches(3), Inches(0.4), title, 16, True, DARK)
    _add_text_box(slide, left + Inches(0.25), top + Inches(1.15), Inches(3), Inches(0.9), body, 12, color=GRAY)


def _apply_morph_transitions(prs: Presentation) -> None:
    """Inject Morph transition XML into every slide (except first)."""
    morph_xml = (
        '<p:transition xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" '
        'spd="med" advClick="1">'
        '<p:morph option="byObject"/>'
        '</p:transition>'
    )
    for idx, slide in enumerate(prs.slides):
        if idx == 0:
            continue
        el = slide._element
        existing = el.find(qn("p:transition"))
        if existing is not None:
            el.remove(existing)
        el.append(parse_xml(morph_xml))


def build_deck() -> Presentation:
    prs = Presentation()
    prs.slide_width = SLIDE_W
    prs.slide_height = SLIDE_H
    blank = prs.slide_layouts[6]

    # ── SLIDE 1: Title ─────────────────────────────────────────────────────
    s = prs.slides.add_slide(blank)
    _set_slide_bg(s, PRIMARY)
    _add_logo_mark(s, Inches(5.9), Inches(1.8), Inches(1.4), "morph_logo")
    _add_text_box(s, Inches(1), Inches(3.5), Inches(11.3), Inches(1), "SmartPay Utilities", 52, True, WHITE, PP_ALIGN.CENTER, "morph_title")
    _add_text_box(s, Inches(1), Inches(4.45), Inches(11.3), Inches(0.6), "Malawi's Utility Super-App", 24, False, RGBColor(0xE9, 0xD5, 0xFF), PP_ALIGN.CENTER, "morph_subtitle")
    _add_text_box(s, Inches(1), Inches(5.3), Inches(11.3), Inches(0.5), "Pay bills • Buy tokens • Stay connected", 16, False, RGBColor(0xC4, 0xB5, 0xFD), PP_ALIGN.CENTER)
    _add_text_box(s, Inches(1), Inches(6.5), Inches(11.3), Inches(0.4), "utilities.mw  |  Investor Pitch 2026  |  Made in Malawi 🇲🇼", 12, False, RGBColor(0xA7, 0x8B, 0xFA), PP_ALIGN.CENTER)

    # ── SLIDE 2: Problem ─────────────────────────────────────────────────────
    s = prs.slides.add_slide(blank)
    _set_slide_bg(s, BG_LIGHT)
    _add_accent_bar(s)
    _add_logo_mark(s, Inches(11.5), Inches(0.45), Inches(0.75), "morph_logo")
    _slide_header(s, "The Problem", "Utility payments in Malawi are broken")
    pains = [
        "⏰  45+ minute queues at ESCOM offices and agents",
        "📱  USSD codes timeout — wrong meter, lost sessions",
        "🧾  Token SMS deleted — no backup, no proof",
        "🔀  5+ apps and channels — nothing unified",
        "📺  Surprise disconnections — no reminders",
        "👥  Shared bills = WhatsApp chaos",
    ]
    _add_bullets(s, Inches(1.2), Inches(2.1), Inches(6), Inches(4.5), pains, 20, DARK)
    _add_rect(s, Inches(7.5), Inches(2.0), Inches(4.8), Inches(4.2), WHITE, "morph_stat_card")
    _add_text_box(s, Inches(7.8), Inches(2.3), Inches(4.2), Inches(0.5), "THE REALITY", 12, True, PRIMARY)
    _add_text_box(s, Inches(7.8), Inches(3.0), Inches(4.2), Inches(1.2), "~20M", 56, True, PRIMARY, name="morph_big_stat")
    _add_text_box(s, Inches(7.8), Inches(4.2), Inches(4.2), Inches(0.5), "Malawians pay utilities monthly", 16, color=GRAY)
    _add_text_box(s, Inches(7.8), Inches(5.0), Inches(4.2), Inches(1.2), "Billions of MK flow through channels that haven't innovated in a decade.", 14, color=GRAY)

    # ── SLIDE 3: Solution ────────────────────────────────────────────────────
    s = prs.slides.add_slide(blank)
    _set_slide_bg(s, WHITE)
    _add_accent_bar(s)
    _add_logo_mark(s, Inches(11.5), Inches(0.45), Inches(0.75), "morph_logo")
    _slide_header(s, "Our Solution", "One app for every utility — built for Malawi")
    _add_text_box(s, Inches(1.2), Inches(2.0), Inches(10), Inches(1), "SmartPay Utilities consolidates electricity, water, and TV payments into a single mobile-first super-app with wallet, rewards, monitoring, and automation.", 20, color=GRAY)
    pillars = [
        ("⚡", "Instant Pay", "ESCOM, water, DStv in 30 sec"),
        ("👛", "Wallet", "Pre-load, auto top-up, P2P"),
        ("🎁", "Rewards", "2% back + referrals"),
        ("📊", "Monitor", "Meters, alerts, insights"),
    ]
    for i, (icon, title, body) in enumerate(pillars):
        _feature_card(s, Inches(1.0 + i * 3.05), Inches(3.5), icon, title, body, PRIMARY)

    # ── SLIDE 4: Market ─────────────────────────────────────────────────────
    s = prs.slides.add_slide(blank)
    _set_slide_bg(s, DARK)
    _add_logo_mark(s, Inches(11.5), Inches(0.45), Inches(0.75), "morph_logo")
    _slide_header(s, "Market Opportunity", "Recurring, non-discretionary, high-frequency", dark=True)
    markets = [
        ("TAM", "MK 180B+", "Total utility payments in Malawi"),
        ("SAM", "MK 45B", "Digitally addressable via mobile money"),
        ("SOM", "MK 2.25B", "5% market share target (Year 3)"),
    ]
    for i, (label, value, desc) in enumerate(markets):
        left = Inches(1.0 + i * 3.9)
        _add_rect(s, left, Inches(2.5), Inches(3.5), Inches(3.5), PRIMARY_LIGHT, f"morph_market_{i}")
        _add_text_box(s, left + Inches(0.3), Inches(2.8), Inches(3), Inches(0.4), label, 14, True, RGBColor(0xE9, 0xD5, 0xFF))
        _add_text_box(s, left + Inches(0.3), Inches(3.3), Inches(3), Inches(0.8), value, 36, True, WHITE)
        _add_text_box(s, left + Inches(0.3), Inches(4.3), Inches(2.9), Inches(1.2), desc, 14, color=RGBColor(0xE9, 0xD5, 0xFF))
    _add_text_box(s, Inches(1.0), Inches(6.3), Inches(11), Inches(0.4), "Mobile money adoption accelerating • ESCOM prepaid growing • Post-COVID digital shift", 14, color=RGBColor(0xA7, 0x8B, 0xFA))

    # ── SLIDE 5: Product — Pay ───────────────────────────────────────────────
    s = prs.slides.add_slide(blank)
    _set_slide_bg(s, BG_LIGHT)
    _add_accent_bar(s)
    _add_logo_mark(s, Inches(11.5), Inches(0.45), Inches(0.75), "morph_logo")
    _slide_header(s, "Product: Pay", "Every utility, one tap")
    providers = [
        ("⚡ ESCOM", "Prepaid electricity tokens", ELECTRIC),
        ("💧 Water", "LWB • BWB • NRW", WATER),
        ("📺 TV", "DStv • GOtv • StarTimes", SECONDARY),
    ]
    for i, (title, desc, color) in enumerate(providers):
        top = Inches(2.2 + i * 1.55)
        _add_rect(s, Inches(1.2), top, Inches(5.5), Inches(1.3), WHITE)
        _add_rect(s, Inches(1.2), top, Inches(0.08), Inches(1.3), color)
        _add_text_box(s, Inches(1.5), top + Inches(0.2), Inches(5), Inches(0.4), title, 20, True, DARK)
        _add_text_box(s, Inches(1.5), top + Inches(0.65), Inches(5), Inches(0.4), desc, 14, color=GRAY)
    features = ["Saved meter numbers", "PDF receipts", "Offline recovery", "PayChangu live API", "Fee shown upfront (4%)"]
    _add_bullets(s, Inches(7.2), Inches(2.2), Inches(5), Inches(4), features, 18, DARK)
    _add_text_box(s, Inches(7.2), Inches(1.85), Inches(5), Inches(0.4), "WHY USERS LOVE IT", 12, True, PRIMARY)

    # ── SLIDE 6: Wallet & Rewards ────────────────────────────────────────────
    s = prs.slides.add_slide(blank)
    _set_slide_bg(s, WHITE)
    _add_accent_bar(s)
    _add_logo_mark(s, Inches(11.5), Inches(0.45), Inches(0.75), "morph_logo")
    _slide_header(s, "Product: Wallet & Rewards", "Retention engine built in")
    _add_rect(s, Inches(1.0), Inches(2.1), Inches(5.5), Inches(4.5), BG_LIGHT, "morph_wallet_card")
    _add_text_box(s, Inches(1.3), Inches(2.4), Inches(5), Inches(0.4), "DIGITAL WALLET", 12, True, PRIMARY)
    wallet_items = ["Pre-load funds for instant pay", "Auto top-up at threshold", "P2P transfers to family", "Pay bills from balance — no wait"]
    _add_bullets(s, Inches(1.3), Inches(2.9), Inches(4.8), Inches(3), wallet_items, 16, DARK)
    _add_rect(s, Inches(6.8), Inches(2.1), Inches(5.5), Inches(4.5), PRIMARY, "morph_rewards_card")
    _add_text_box(s, Inches(7.1), Inches(2.4), Inches(5), Inches(0.4), "LOYALTY PROGRAM", 12, True, RGBColor(0xE9, 0xD5, 0xFF))
    reward_items = ["2% rewards on every payment", "+500 pts per referral", "9 achievements + leaderboard", "Redeem to wallet or discounts"]
    _add_bullets(s, Inches(7.1), Inches(2.9), Inches(4.8), Inches(3), reward_items, 16, WHITE)

    # ── SLIDE 7: Monitor & Automate ──────────────────────────────────────────
    s = prs.slides.add_slide(blank)
    _set_slide_bg(s, DARK)
    _add_logo_mark(s, Inches(11.5), Inches(0.45), Inches(0.75), "morph_logo")
    _slide_header(s, "Product: Monitor & Automate", "Prevent disconnections before they happen", dark=True)
    _feature_card(s, Inches(1.0), Inches(2.2), "📊", "Usage Insights", "6-month trends, category breakdown, budgets", SECONDARY)
    _feature_card(s, Inches(4.7), Inches(2.2), "🔔", "Smart Reminders", "DStv expiry, low meter balance alerts", ELECTRIC)
    _feature_card(s, Inches(8.4), Inches(2.2), "🤖", "Automation", "Scheduled payments, AI predictions", ACCENT_GREEN)
    _add_text_box(s, Inches(1.0), Inches(5.0), Inches(11), Inches(1.5), "No USSD code tells you how much you spent on electricity last month.\nSmartPay turns utility data into actionable intelligence.", 18, color=RGBColor(0xD1, 0xD5, 0xDB))

    # ── SLIDE 8: Together ──────────────────────────────────────────────────────
    s = prs.slides.add_slide(blank)
    _set_slide_bg(s, BG_LIGHT)
    _add_accent_bar(s)
    _add_logo_mark(s, Inches(11.5), Inches(0.45), Inches(0.75), "morph_logo")
    _slide_header(s, "Product: Together", "Community payments — our secret weapon")
    _add_rect(s, Inches(1.0), Inches(2.1), Inches(5.3), Inches(4.3), WHITE)
    _add_text_box(s, Inches(1.3), Inches(2.4), Inches(4.8), Inches(0.4), "Split Bills", 22, True, PRIMARY)
    split_items = ["Create household groups", "Equal or custom splits", "Track who paid", "Auto-pay when collected", "No more WhatsApp chasing"]
    _add_bullets(s, Inches(1.3), Inches(3.0), Inches(4.6), Inches(3), split_items, 15, GRAY)
    _add_rect(s, Inches(6.8), Inches(2.1), Inches(5.3), Inches(4.3), WHITE)
    _add_text_box(s, Inches(7.1), Inches(2.4), Inches(4.8), Inches(0.4), "QR & Corporate", 22, True, PRIMARY)
    corp_items = ["QR scan-to-pay any meter", "Landlord wall QR for tenants", "Organization bulk dashboard", "Cheque payment workflows", "Employee meter management"]
    _add_bullets(s, Inches(7.1), Inches(3.0), Inches(4.6), Inches(3), corp_items, 15, GRAY)

    # ── SLIDE 9: How It Works ──────────────────────────────────────────────────
    s = prs.slides.add_slide(blank)
    _set_slide_bg(s, WHITE)
    _add_accent_bar(s)
    _add_logo_mark(s, Inches(11.5), Inches(0.45), Inches(0.75), "morph_logo")
    _slide_header(s, "How It Works", "30 seconds from tap to token")
    steps = [
        ("1", "Open App", "PIN or biometric login"),
        ("2", "Select Utility", "Saved meter or new"),
        ("3", "Confirm & Pay", "Wallet or PayChangu"),
        ("4", "Get Token", "Instant + PDF receipt"),
    ]
    for i, (num, title, desc) in enumerate(steps):
        left = Inches(0.9 + i * 3.1)
        _add_circle(s, left + Inches(1.0), Inches(2.5), Inches(0.9), PRIMARY, f"morph_step_{i}")
        _add_text_box(s, left + Inches(1.0), Inches(2.65), Inches(0.9), Inches(0.6), num, 28, True, WHITE, PP_ALIGN.CENTER)
        _add_text_box(s, left, Inches(3.7), Inches(2.9), Inches(0.4), title, 18, True, DARK, PP_ALIGN.CENTER)
        _add_text_box(s, left, Inches(4.15), Inches(2.9), Inches(0.6), desc, 13, color=GRAY, align=PP_ALIGN.CENTER)
        if i < 3:
            conn = s.shapes.add_connector(MSO_CONNECTOR.STRAIGHT, left + Inches(2.5), Inches(2.95), left + Inches(3.0), Inches(2.95))
            conn.line.color.rgb = PRIMARY_LIGHT
            conn.line.width = Pt(2)
    _add_text_box(s, Inches(1.0), Inches(5.5), Inches(11), Inches(0.8), "Powered by PayChangu  •  FastAPI backend  •  Flutter iOS/Android  •  English + Chichewa", 14, color=GRAY, align=PP_ALIGN.CENTER)

    # ── SLIDE 10: Competition ──────────────────────────────────────────────────
    s = prs.slides.add_slide(blank)
    _set_slide_bg(s, DARK)
    _add_logo_mark(s, Inches(11.5), Inches(0.45), Inches(0.75), "morph_logo")
    _slide_header(s, "Why SmartPay Wins", "Purpose-built beats generic every time", dark=True)
    headers = ["Feature", "USSD", "Banks", "Agents", "SmartPay"]
    col_w = [Inches(3.2), Inches(1.8), Inches(1.8), Inches(1.8), Inches(2.2)]
    rows = [
        ["All utilities in one app", "✗", "Partial", "✗", "✓"],
        ["Saved meters & history", "✗", "✗", "✗", "✓"],
        ["Rewards & referrals", "✗", "✗", "✗", "✓"],
        ["Split bills & groups", "✗", "✗", "✗", "✓"],
        ["Meter monitoring", "✗", "✗", "✗", "✓"],
        ["24/7 instant delivery", "✓", "✓", "✗", "✓"],
    ]
    top = Inches(2.0)
    left_start = Inches(0.8)
    for c, h in enumerate(headers):
        left = left_start + sum(col_w[:c], Inches(0))
        color = ACCENT_GREEN if c == 4 else RGBColor(0xE9, 0xD5, 0xFF)
        _add_text_box(s, left, top, col_w[c], Inches(0.4), h, 13, True, color)
    for r, row in enumerate(rows):
        y = top + Inches(0.45 + r * 0.55)
        for c, cell in enumerate(row):
            left = left_start + sum(col_w[:c], Inches(0))
            bold = c == 0 or c == 4
            clr = ACCENT_GREEN if c == 4 and cell == "✓" else (WHITE if c == 4 else RGBColor(0xD1, 0xD5, 0xDB))
            _add_text_box(s, left, y, col_w[c], Inches(0.4), cell, 13, bold, clr)

    # ── SLIDE 11: Business Model ───────────────────────────────────────────────
    s = prs.slides.add_slide(blank)
    _set_slide_bg(s, BG_LIGHT)
    _add_accent_bar(s)
    _add_logo_mark(s, Inches(11.5), Inches(0.45), Inches(0.75), "morph_logo")
    _slide_header(s, "Business Model", "Simple, transparent, high-margin")
    _add_rect(s, Inches(1.0), Inches(2.0), Inches(3.5), Inches(2.5), WHITE, "morph_rev_1")
    _add_text_box(s, Inches(1.3), Inches(2.3), Inches(3), Inches(0.8), "4%", 48, True, PRIMARY)
    _add_text_box(s, Inches(1.3), Inches(3.2), Inches(3), Inches(0.8), "Platform fee on every transaction", 14, color=GRAY)
    _add_rect(s, Inches(4.9), Inches(2.0), Inches(3.5), Inches(2.5), WHITE, "morph_rev_2")
    _add_text_box(s, Inches(5.2), Inches(2.3), Inches(3), Inches(0.8), "MK 600", 36, True, SUCCESS)
    _add_text_box(s, Inches(5.2), Inches(3.2), Inches(3), Inches(0.8), "Revenue per MK 15K transaction", 14, color=GRAY)
    _add_rect(s, Inches(8.8), Inches(2.0), Inches(3.5), Inches(2.5), WHITE, "morph_rev_3")
    _add_text_box(s, Inches(9.1), Inches(2.3), Inches(3), Inches(0.8), "~75%", 36, True, SECONDARY)
    _add_text_box(s, Inches(9.1), Inches(3.2), Inches(3), Inches(0.8), "Estimated gross margin", 14, color=GRAY)
    future = ["Corporate SaaS (bulk admin)", "B2B API for property managers", "Premium analytics subscription", "Partnership CPA (telco, solar)"]
    _add_text_box(s, Inches(1.0), Inches(4.8), Inches(5), Inches(0.4), "FUTURE REVENUE STREAMS", 12, True, PRIMARY)
    _add_bullets(s, Inches(1.0), Inches(5.2), Inches(5.5), Inches(2), future, 14, GRAY)
    _add_text_box(s, Inches(7.0), Inches(4.8), Inches(5), Inches(2), "Retention drivers:\nWallet float • Saved meters • Scheduled bills\nRewards balance • Group memberships", 14, color=DARK)

    # ── SLIDE 12: Traction ─────────────────────────────────────────────────────
    s = prs.slides.add_slide(blank)
    _set_slide_bg(s, WHITE)
    _add_accent_bar(s)
    _add_logo_mark(s, Inches(11.5), Inches(0.45), Inches(0.75), "morph_logo")
    _slide_header(s, "Traction & Product", TRACTION["stage"])
    stat_cards = [
        (TRACTION["screens"], "App Screens", "morph_stat_0"),
        (TRACTION["tests"], "Tests Passing", "morph_stat_1"),
        (TRACTION["api_modules"], "API Modules", "morph_stat_2"),
        (TRACTION["providers"], "Utility Providers", "morph_stat_3"),
    ]
    for i, (value, label, name) in enumerate(stat_cards):
        left = Inches(0.9 + i * 3.05)
        _add_rect(s, left, Inches(2.0), Inches(2.85), Inches(1.8), BG_LIGHT, name)
        _add_text_box(s, left + Inches(0.15), Inches(2.15), Inches(2.55), Inches(0.9), value, 32, True, PRIMARY, PP_ALIGN.CENTER)
        _add_text_box(s, left + Inches(0.15), Inches(3.0), Inches(2.55), Inches(0.5), label, 12, color=GRAY, align=PP_ALIGN.CENTER)
    traction = [
        ("✅", "Live at utilities.mw", "Production deployment active"),
        ("✅", "PayChangu Bills API", "Live payment rails integrated"),
        ("✅", "iOS & Android apps", "35 Flutter screens shipped"),
        ("✅", f"{TRACTION['product_pillars']} product pillars", "Wallet, rewards, QR, split bills, monitoring"),
        ("✅", "WhatsApp bot ready", "Feature-phone reach pipeline"),
        ("✅", "Security hardened", "2FA, fraud alerts, rate limiting"),
    ]
    for i, (icon, title, desc) in enumerate(traction):
        col = i % 2
        row = i // 2
        left = Inches(1.0 + col * 6.0)
        top = Inches(4.1 + row * 1.05)
        _add_text_box(s, left, top, Inches(0.5), Inches(0.4), icon, 16, color=SUCCESS)
        _add_text_box(s, left + Inches(0.5), top, Inches(5), Inches(0.35), title, 14, True, DARK)
        _add_text_box(s, left + Inches(0.5), top + Inches(0.32), Inches(5), Inches(0.35), desc, 11, color=GRAY)
    _add_rect(s, Inches(1.0), Inches(6.35), Inches(11.3), Inches(0.75), PRIMARY, "morph_cta_traction")
    _add_text_box(
        s, Inches(1.3), Inches(6.48), Inches(10.7), Inches(0.5),
        f"🎯  Growth target: {TRACTION['growth_target']}  •  Update user/GMV metrics in pitch/team_config.py as you scale",
        12, False, WHITE,
    )

    # ── SLIDE 13: GTM ──────────────────────────────────────────────────────────
    s = prs.slides.add_slide(blank)
    _set_slide_bg(s, DARK)
    _add_logo_mark(s, Inches(11.5), Inches(0.45), Inches(0.75), "morph_logo")
    _slide_header(s, "Go-to-Market", "Three phases to market leadership", dark=True)
    phases = [
        ("Phase 1", "Months 1–3", "1K users • Referral blitz • Campus ambassadors"),
        ("Phase 2", "Months 4–9", "10K users • DStv campaigns • Corporate pilots"),
        ("Phase 3", "Months 10–18", "50K users • WhatsApp bot • Break-even path"),
    ]
    for i, (phase, period, goal) in enumerate(phases):
        left = Inches(0.9 + i * 4.1)
        _add_rect(s, left, Inches(2.3), Inches(3.7), Inches(3.8), PRIMARY_LIGHT, f"morph_phase_{i}")
        _add_text_box(s, left + Inches(0.3), Inches(2.6), Inches(3.2), Inches(0.4), phase, 14, True, RGBColor(0xE9, 0xD5, 0xFF))
        _add_text_box(s, left + Inches(0.3), Inches(3.1), Inches(3.2), Inches(0.4), period, 20, True, WHITE)
        _add_text_box(s, left + Inches(0.3), Inches(3.8), Inches(3.1), Inches(2), goal, 14, color=RGBColor(0xE9, 0xD5, 0xFF))
    _add_text_box(s, Inches(1.0), Inches(6.3), Inches(11), Inches(0.4), "Channels: Referrals • Social • Landlords • Radio • WhatsApp • Corporate B2B", 13, color=RGBColor(0xA7, 0x8B, 0xFA))

    # ── SLIDE 14: Financials ───────────────────────────────────────────────────
    s = prs.slides.add_slide(blank)
    _set_slide_bg(s, BG_LIGHT)
    _add_accent_bar(s)
    _add_logo_mark(s, Inches(11.5), Inches(0.45), Inches(0.75), "morph_logo")
    _slide_header(s, "Financial Projections", "Illustrative 3-year model — customize with your data")
    years = ["Year 1", "Year 2", "Year 3"]
    metrics = [
        ("Users", "35K", "120K", "300K"),
        ("Annual GMV", "MK 2.5B", "MK 12B", "MK 35B"),
        ("Net Revenue", "MK 50M", "MK 240M", "MK 650M"),
    ]
    for r, (label, y1, y2, y3) in enumerate(metrics):
        y = Inches(2.1 + r * 1.35)
        _add_text_box(s, Inches(1.2), y, Inches(2.5), Inches(0.5), label, 16, True, DARK)
        for c, val in enumerate([y1, y2, y3]):
            _add_rect(s, Inches(4.0 + c * 2.8), y, Inches(2.4), Inches(1.0), WHITE)
            _add_text_box(s, Inches(4.0 + c * 2.8), y + Inches(0.05), Inches(2.4), Inches(0.35), years[c], 10, True, PRIMARY, PP_ALIGN.CENTER)
            _add_text_box(s, Inches(4.0 + c * 2.8), y + Inches(0.4), Inches(2.4), Inches(0.5), val, 18, True, DARK, PP_ALIGN.CENTER)
    _add_text_box(s, Inches(1.2), Inches(5.8), Inches(11), Inches(1), "LTV:CAC target > 3:1  •  50% gross margin  •  Break-even ~MK 8M net rev/month\nSee FINANCIAL_MODEL_TEMPLATE.md for full spreadsheet model", 13, color=GRAY)

    # ── SLIDE 15: Team ─────────────────────────────────────────────────────────
    s = prs.slides.add_slide(blank)
    _set_slide_bg(s, WHITE)
    _add_accent_bar(s)
    _add_logo_mark(s, Inches(11.5), Inches(0.45), Inches(0.75), "morph_logo")
    _slide_header(s, "The Team", "Malawi-built. Product-obsessed. Ready to scale.")
    founder = FOUNDERS[0]
    _add_rect(s, Inches(1.0), Inches(2.0), Inches(5.5), Inches(4.3), BG_LIGHT, "morph_founder_card")
    _add_circle(s, Inches(1.4), Inches(2.35), Inches(1.1), PRIMARY, "morph_founder_avatar")
    _add_text_box(s, Inches(1.55), Inches(2.55), Inches(0.8), Inches(0.6), founder["name"].split()[0][0], 28, True, WHITE, PP_ALIGN.CENTER)
    _add_text_box(s, Inches(2.7), Inches(2.45), Inches(3.5), Inches(0.45), founder["name"], 22, True, DARK)
    _add_text_box(s, Inches(2.7), Inches(2.9), Inches(3.5), Inches(0.35), founder["role"], 14, True, PRIMARY)
    _add_text_box(s, Inches(2.7), Inches(3.25), Inches(3.5), Inches(0.3), founder["email"], 11, color=GRAY)
    _add_text_box(s, Inches(1.3), Inches(3.75), Inches(5), Inches(2.2), founder["bio"], 13, color=GRAY)
    _add_text_box(s, Inches(7.0), Inches(2.0), Inches(5), Inches(0.4), "ADVISORY NETWORK", 12, True, PRIMARY)
    for i, advisor in enumerate(ADVISORS):
        top = Inches(2.45 + i * 1.35)
        _add_rect(s, Inches(7.0), top, Inches(5.3), Inches(1.2), BG_LIGHT, f"morph_advisor_{i}")
        _add_text_box(s, Inches(7.25), top + Inches(0.12), Inches(4.8), Inches(0.35), advisor["name"], 14, True, DARK)
        _add_text_box(s, Inches(7.25), top + Inches(0.42), Inches(4.8), Inches(0.3), advisor["role"], 11, True, SECONDARY)
        _add_text_box(s, Inches(7.25), top + Inches(0.72), Inches(4.8), Inches(0.4), advisor["bio"], 10, color=GRAY)
    _add_text_box(s, Inches(1.0), Inches(6.45), Inches(11), Inches(0.4), "Key hires planned: Head of Growth • Customer Success • Compliance Advisor", 12, color=GRAY)

    # ── SLIDE 16: The Ask ──────────────────────────────────────────────────────
    s = prs.slides.add_slide(blank)
    _set_slide_bg(s, PRIMARY)
    _add_logo_mark(s, Inches(11.5), Inches(0.45), Inches(0.75), "morph_logo")
    _add_text_box(s, Inches(1.0), Inches(0.6), Inches(10), Inches(0.8), "The Ask", 40, True, WHITE, name="morph_title")
    _add_text_box(s, Inches(1.0), Inches(1.8), Inches(5), Inches(0.8), f"Raising: {FUNDING_ASK}", 28, True, RGBColor(0xE9, 0xD5, 0xFF))
    uses = [
        ("40%", "User acquisition & brand"),
        ("30%", "Product engineering"),
        ("15%", "Operations & compliance"),
        ("10%", "Partnerships"),
        ("5%", "Legal & licensing"),
    ]
    for i, (pct, label) in enumerate(uses):
        y = Inches(2.8 + i * 0.75)
        _add_text_box(s, Inches(1.2), y, Inches(1), Inches(0.5), pct, 22, True, WHITE)
        _add_text_box(s, Inches(2.3), y, Inches(4), Inches(0.5), label, 18, color=RGBColor(0xE9, 0xD5, 0xFF))
    milestones = [
        "50,000 registered users",
        "MK 100M+ monthly GMV",
        "3+ corporate accounts",
        "Series A ready in 18 months",
    ]
    _add_text_box(s, Inches(7.0), Inches(2.5), Inches(5), Inches(0.4), "18-MONTH MILESTONES", 12, True, RGBColor(0xC4, 0xB5, 0xFD))
    _add_bullets(s, Inches(7.0), Inches(3.0), Inches(5.5), Inches(3), milestones, 16, WHITE)

    # ── SLIDE 17: Vision / Close ───────────────────────────────────────────────
    s = prs.slides.add_slide(blank)
    _set_slide_bg(s, DARK)
    _add_logo_mark(s, Inches(5.9), Inches(1.5), Inches(1.4), "morph_logo")
    _add_text_box(s, Inches(1), Inches(3.3), Inches(11.3), Inches(1), "The Utility Layer for Africa", 44, True, WHITE, PP_ALIGN.CENTER, "morph_title")
    _add_text_box(s, Inches(1), Inches(4.3), Inches(11.3), Inches(0.8), "Starting in Malawi. Scaling across the region.", 22, False, RGBColor(0xA7, 0x8B, 0xFA), PP_ALIGN.CENTER, "morph_subtitle")
    _add_text_box(s, Inches(1), Inches(5.3), Inches(11.3), Inches(0.5), "Pay bills. Buy tokens. Stay connected.", 18, False, RGBColor(0x8B, 0x5C, 0xF6), PP_ALIGN.CENTER)
    _add_text_box(s, Inches(1), Inches(6.2), Inches(11.3), Inches(0.5), "support@smartpay.mw  •  0994123079  •  utilities.mw", 14, False, GRAY, PP_ALIGN.CENTER)

    _apply_morph_transitions(prs)
    return prs


def main() -> None:
    prs = build_deck()
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    prs.save(str(OUTPUT))
    print(f"✅ Pitch deck saved: {OUTPUT}")
    print(f"   Slides: {len(prs.slides)}")
    print("   Open in Microsoft PowerPoint 2016+ or Office 365 for Morph transitions.")


if __name__ == "__main__":
    main()
