#!/usr/bin/env python3
"""Generate printable investor one-pager PDF."""

from pathlib import Path

from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import cm
from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle

from team_config import (
    COMPANY,
    FUNDING_ASK_SHORT,
    SUPPORT_EMAIL,
    SUPPORT_PHONE,
    TRACTION,
    WEBSITE,
)

OUTPUT = Path(__file__).resolve().parent / "SmartPay_Investor_One_Pager.pdf"

PRIMARY = colors.HexColor("#5B21B6")
PRIMARY_LIGHT = colors.HexColor("#7C3AED")
DARK = colors.HexColor("#1A1A2E")
GRAY = colors.HexColor("#6B7280")
BG = colors.HexColor("#F5F3FF")
WHITE = colors.white
GREEN = colors.HexColor("#2D7A4F")


def build_pdf() -> None:
    doc = SimpleDocTemplate(
        str(OUTPUT),
        pagesize=A4,
        rightMargin=1.4 * cm,
        leftMargin=1.4 * cm,
        topMargin=1.2 * cm,
        bottomMargin=1.2 * cm,
    )
    styles = getSampleStyleSheet()
    title_style = ParagraphStyle(
        "Title",
        parent=styles["Heading1"],
        fontSize=22,
        textColor=WHITE,
        spaceAfter=4,
        leading=26,
    )
    subtitle_style = ParagraphStyle(
        "Subtitle",
        parent=styles["Normal"],
        fontSize=10,
        textColor=colors.HexColor("#E9D5FF"),
        spaceAfter=0,
    )
    h2 = ParagraphStyle("H2", parent=styles["Heading2"], fontSize=11, textColor=PRIMARY, spaceBefore=8, spaceAfter=4)
    body = ParagraphStyle("Body", parent=styles["Normal"], fontSize=9, textColor=DARK, leading=12)
    small = ParagraphStyle("Small", parent=styles["Normal"], fontSize=8, textColor=GRAY, leading=10)

    story = []

    # Header band
    header_data = [[Paragraph(f"⚡ {COMPANY}", title_style), ""]]
    header = Table(header_data, colWidths=[14 * cm, 3 * cm])
    header.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, -1), PRIMARY),
                ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
                ("LEFTPADDING", (0, 0), (-1, -1), 12),
                ("RIGHTPADDING", (0, 0), (-1, -1), 12),
                ("TOPPADDING", (0, 0), (-1, -1), 10),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 6),
            ]
        )
    )
    story.append(header)
    sub = Table([[Paragraph("Malawi's Utility Super-App — Pay • Wallet • Rewards • Monitor • Automate", subtitle_style)]], colWidths=[17 * cm])
    sub.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, -1), PRIMARY_LIGHT),
                ("LEFTPADDING", (0, 0), (-1, -1), 12),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 10),
            ]
        )
    )
    story.append(sub)
    story.append(Spacer(1, 0.35 * cm))

    # Problem / Solution two-column
    story.append(Paragraph("PROBLEM", h2))
    problems = [
        "• 5+ ways to pay utilities — USSD, banks, agents, queues",
        "• Lost token SMS, no payment history or receipts",
        "• No rewards, reminders, or bill splitting",
        "• Surprise disconnections when meters run out",
    ]
    solutions = [
        "• One app: ESCOM, water (LWB/BWB/NRW), DStv/GOtv/StarTimes",
        "• Instant tokens + PDF receipts via live PayChangu API",
        "• 2% rewards, wallet, split bills, meter monitoring",
        "• Smart reminders + scheduled auto-pay",
    ]
    ps_data = [
        [
            Paragraph("<br/>".join(problems), body),
            Paragraph("<br/>".join(solutions), body),
        ]
    ]
    ps_table = Table(ps_data, colWidths=[8.5 * cm, 8.5 * cm])
    ps_table.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (0, 0), colors.HexColor("#FEE2E2")),
                ("BACKGROUND", (1, 0), (1, 0), colors.HexColor("#D1FAE5")),
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
                ("LEFTPADDING", (0, 0), (-1, -1), 8),
                ("RIGHTPADDING", (0, 0), (-1, -1), 8),
                ("TOPPADDING", (0, 0), (-1, -1), 8),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 8),
            ]
        )
    )
    story.append(ps_table)
    story.append(Spacer(1, 0.25 * cm))

    # Traction stats row
    story.append(Paragraph("TRACTION & PRODUCT", h2))
    stats = [
        [TRACTION["screens"], TRACTION["tests"], TRACTION["api_modules"], TRACTION["providers"]],
        ["App Screens", "Tests Passing", "API Modules", "Utility Providers"],
    ]
    stats_table = Table(stats, colWidths=[4.25 * cm] * 4)
    stats_table.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, 0), PRIMARY),
                ("TEXTCOLOR", (0, 0), (-1, 0), WHITE),
                ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
                ("FONTSIZE", (0, 0), (-1, 0), 16),
                ("ALIGN", (0, 0), (-1, -1), "CENTER"),
                ("FONTSIZE", (0, 1), (-1, 1), 8),
                ("TEXTCOLOR", (0, 1), (-1, 1), GRAY),
                ("BACKGROUND", (0, 1), (-1, 1), BG),
                ("TOPPADDING", (0, 0), (-1, -1), 6),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 6),
            ]
        )
    )
    story.append(stats_table)
    story.append(Spacer(1, 0.15 * cm))
    story.append(
        Paragraph(
            f"<b>Stage:</b> {TRACTION['stage']} &nbsp;|&nbsp; "
            f"<b>Growth target:</b> {TRACTION['growth_target']} &nbsp;|&nbsp; "
            f"<b>Live:</b> {WEBSITE}",
            small,
        )
    )
    story.append(Spacer(1, 0.25 * cm))

    # Market + Business model
    market_biz = [
        [
            Paragraph(
                "<b>MARKET</b><br/>~20M population • High mobile money adoption<br/>"
                "TAM MK 180B+ • SAM MK 45B digital • SOM 5% = MK 2.25B/yr",
                body,
            ),
            Paragraph(
                "<b>BUSINESS MODEL</b><br/>4% platform fee per transaction<br/>"
                "~75% gross margin • 2% loyalty drives retention<br/>"
                "Future: corporate SaaS, B2B API, partnerships",
                body,
            ),
        ]
    ]
    mb = Table(market_biz, colWidths=[8.5 * cm, 8.5 * cm])
    mb.setStyle(
        TableStyle(
            [
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
                ("LEFTPADDING", (0, 0), (-1, -1), 0),
                ("RIGHTPADDING", (0, 0), (-1, -1), 8),
            ]
        )
    )
    story.append(mb)
    story.append(Spacer(1, 0.2 * cm))

    # Why we win
    story.append(Paragraph("WHY SMARTPAY WINS", h2))
    wins = (
        "✓ Purpose-built for utilities &nbsp; ✓ Rewards & referrals &nbsp; ✓ Split bills & groups &nbsp; "
        "✓ Meter monitoring &nbsp; ✓ EN + Chichewa &nbsp; ✓ 24/7 instant delivery &nbsp; ✓ Corporate bulk pay"
    )
    story.append(Paragraph(wins, body))
    story.append(Spacer(1, 0.25 * cm))

    # The Ask
    ask_data = [[
        Paragraph(f"<b>THE ASK: {FUNDING_ASK_SHORT}</b>", ParagraphStyle("Ask", parent=body, fontSize=11, textColor=WHITE)),
    ]]
    ask_table = Table(ask_data, colWidths=[17 * cm])
    ask_table.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, -1), PRIMARY),
                ("LEFTPADDING", (0, 0), (-1, -1), 10),
                ("TOPPADDING", (0, 0), (-1, -1), 8),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 8),
            ]
        )
    )
    story.append(ask_table)
    story.append(Spacer(1, 0.15 * cm))
    story.append(
        Paragraph(
            "Use of funds: 40% growth • 30% product • 15% ops • 10% partnerships • 5% legal<br/>"
            "18-month goal: 50K users • MK 100M/mo GMV • Series A ready",
            body,
        )
    )
    story.append(Spacer(1, 0.3 * cm))

    # Elevator pitch box
    pitch = (
        '"Malawians pay for electricity, water, and TV through USSD codes and queues — none offer history, '
        "rewards, or reminders. SmartPay is the first app built exclusively for this: buy an ESCOM token in "
        "30 seconds, earn 2% back, split bills, and never get disconnected. We're live at utilities.mw with "
        f'PayChangu — raising {FUNDING_ASK_SHORT} to reach 50,000 users in 18 months."'
    )
    pitch_table = Table([[Paragraph(pitch, ParagraphStyle("Pitch", parent=body, fontSize=8.5, textColor=DARK, leading=11))]], colWidths=[17 * cm])
    pitch_table.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, -1), BG),
                ("BOX", (0, 0), (-1, -1), 0.5, PRIMARY),
                ("LEFTPADDING", (0, 0), (-1, -1), 10),
                ("RIGHTPADDING", (0, 0), (-1, -1), 10),
                ("TOPPADDING", (0, 0), (-1, -1), 8),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 8),
            ]
        )
    )
    story.append(pitch_table)
    story.append(Spacer(1, 0.35 * cm))

    footer = Paragraph(
        f"{SUPPORT_EMAIL} &nbsp;•&nbsp; {SUPPORT_PHONE} &nbsp;•&nbsp; {WEBSITE} &nbsp;•&nbsp; Made in Malawi 🇲🇼",
        ParagraphStyle("Footer", parent=small, alignment=1, textColor=GRAY),
    )
    story.append(footer)

    doc.build(story)
    print(f"✅ One-pager PDF saved: {OUTPUT}")


if __name__ == "__main__":
    build_pdf()
