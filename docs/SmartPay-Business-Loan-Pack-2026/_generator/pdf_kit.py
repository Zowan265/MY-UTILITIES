#!/usr/bin/env python3
"""Shared SmartPay PDF brand kit — header, footer, cover, styles."""
from __future__ import annotations

from pathlib import Path

from reportlab.lib.colors import HexColor, white, black, Color
from reportlab.lib.enums import TA_LEFT, TA_CENTER, TA_JUSTIFY, TA_RIGHT
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import mm
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (
    BaseDocTemplate,
    Frame,
    PageTemplate,
    Paragraph,
    Spacer,
    Table,
    TableStyle,
    Image,
    KeepTogether,
    ListFlowable,
    ListItem,
    PageBreak,
    CondPageBreak,
    HRFlowable,
    Flowable,
)

ROOT = Path(__file__).resolve().parents[1]
LOGOS = ROOT / "logos"
IMAGES = ROOT / "images"
FONTS = Path(__file__).resolve().parent / "fonts"

DEEP = HexColor("#0F2E2B")
TEAL = HexColor("#226D64")
MINT = HexColor("#99E1D9")
MUTED = HexColor("#5B716E")
BORDER = HexColor("#D5E8E5")
PAPER = HexColor("#F5F9F9")
GOLD = HexColor("#F59E0B")
BLUE = HexColor("#3B82F6")
INK = HexColor("#0F2E2B")

PAGE_W, PAGE_H = A4
LEFT = 16 * mm
RIGHT = 16 * mm
TOP = 22 * mm
BOTTOM = 16 * mm


def register_fonts() -> None:
    mapping = {
        "PJS": "PlusJakartaSans-Regular.ttf",
        "PJS-Med": "PlusJakartaSans-Medium.ttf",
        "PJS-Sem": "PlusJakartaSans-SemiBold.ttf",
        "PJS-Bold": "PlusJakartaSans-Bold.ttf",
        "PJS-XBold": "PlusJakartaSans-ExtraBold.ttf",
    }
    for name, fn in mapping.items():
        pdfmetrics.registerFont(TTFont(name, str(FONTS / fn)))


register_fonts()


def styles():
    ss = getSampleStyleSheet()
    s = {
        "h1": ParagraphStyle(
            "h1", fontName="PJS-XBold", fontSize=16, leading=20, textColor=DEEP,
            spaceBefore=10, spaceAfter=6, tracking=-0.2,
        ),
        "h2": ParagraphStyle(
            "h2", fontName="PJS-Bold", fontSize=12.5, leading=16, textColor=TEAL,
            spaceBefore=9, spaceAfter=4,
        ),
        "h3": ParagraphStyle(
            "h3", fontName="PJS-Sem", fontSize=10.5, leading=14, textColor=DEEP,
            spaceBefore=7, spaceAfter=3,
        ),
        "body": ParagraphStyle(
            "body", fontName="PJS", fontSize=9.2, leading=13.2, textColor=INK,
            alignment=TA_JUSTIFY, spaceAfter=6,
        ),
        "bullet": ParagraphStyle(
            "bullet", fontName="PJS", fontSize=9.2, leading=13, textColor=INK,
            leftIndent=10, spaceAfter=2,
        ),
        "caption": ParagraphStyle(
            "caption", fontName="PJS-Med", fontSize=8, leading=11, textColor=MUTED,
            alignment=TA_CENTER, spaceBefore=2, spaceAfter=10,
        ),
        "kicker": ParagraphStyle(
            "kicker", fontName="PJS-Sem", fontSize=7.5, leading=10, textColor=TEAL,
            spaceBefore=2, spaceAfter=1, tracking=1.4,
        ),
        "cover_kicker": ParagraphStyle(
            "cover_kicker", fontName="PJS-Sem", fontSize=9, leading=12, textColor=MINT,
            tracking=1.6,
        ),
        "cover_title": ParagraphStyle(
            "cover_title", fontName="PJS-XBold", fontSize=28, leading=34, textColor=white,
            tracking=-0.4,
        ),
        "cover_sub": ParagraphStyle(
            "cover_sub", fontName="PJS", fontSize=11, leading=15, textColor=MINT,
        ),
        "small": ParagraphStyle(
            "small", fontName="PJS", fontSize=8, leading=11, textColor=MUTED,
        ),
        "table": ParagraphStyle(
            "table", fontName="PJS", fontSize=7.6, leading=10, textColor=INK,
        ),
        "table_h": ParagraphStyle(
            "table_h", fontName="PJS-Sem", fontSize=7.6, leading=10, textColor=DEEP,
        ),
        "quote": ParagraphStyle(
            "quote", fontName="PJS-Med", fontSize=10, leading=14, textColor=DEEP,
            leftIndent=8, rightIndent=8, spaceBefore=4, spaceAfter=8,
        ),
        "footer": ParagraphStyle(
            "footer", fontName="PJS", fontSize=7, leading=9, textColor=MUTED,
        ),
        "center": ParagraphStyle(
            "center", fontName="PJS", fontSize=9, leading=12, textColor=INK, alignment=TA_CENTER,
        ),
    }
    return s


S = styles()


class AccentBar(Flowable):
    def __init__(self, width=40 * mm, height=2.2):
        super().__init__()
        self.width = width
        self.height = height

    def draw(self):
        self.canv.setFillColor(MINT)
        self.canv.roundRect(0, 0, self.width, self.height, 1, fill=1, stroke=0)


class Callout(Flowable):
    def __init__(self, title: str, body: str, width: float, tint=MINT):
        super().__init__()
        self.title = title
        self.body = body
        self.box_width = width
        self.tint = tint
        inner = width - 12
        self.p_title = Paragraph(title, S["h3"])
        self.p_body = Paragraph(body, S["body"])
        tw, th = self.p_title.wrap(inner, 200)
        bw, bh = self.p_body.wrap(inner, 800)
        self.height = th + bh + 16

    def wrap(self, aw, ah):
        return self.box_width, self.height

    def draw(self):
        self.canv.setFillColor(HexColor("#EDF7F6"))
        self.canv.setStrokeColor(self.tint)
        self.canv.setLineWidth(2)
        self.canv.roundRect(0, 0, self.box_width, self.height, 6, fill=1, stroke=1)
        self.canv.setStrokeColor(TEAL)
        self.canv.setLineWidth(3)
        self.canv.line(1.5, 4, 1.5, self.height - 4)
        inner = self.box_width - 12
        tw, th = self.p_title.wrap(inner, 200)
        self.p_title.drawOn(self.canv, 8, self.height - th - 6)
        bw, bh = self.p_body.wrap(inner, 800)
        self.p_body.drawOn(self.canv, 8, 6)


def header_footer(canvas, doc, running: str):
    canvas.saveState()
    # top mint rule
    canvas.setFillColor(MINT)
    canvas.rect(0, PAGE_H - 7, PAGE_W, 7, fill=1, stroke=0)
    logo = str(LOGOS / "smartpay-icon-256.png")
    try:
        canvas.drawImage(logo, LEFT, PAGE_H - 18 * mm, width=9 * mm, height=9 * mm, mask="auto")
    except Exception:
        pass
    canvas.setFillColor(DEEP)
    canvas.setFont("PJS-Bold", 8.5)
    canvas.drawString(LEFT + 11 * mm, PAGE_H - 12.2 * mm, "SmartPay Utilities Limited")
    canvas.setFillColor(MUTED)
    canvas.setFont("PJS", 7.5)
    canvas.drawRightString(PAGE_W - RIGHT, PAGE_H - 12.2 * mm, running)
    canvas.setStrokeColor(BORDER)
    canvas.setLineWidth(0.4)
    canvas.line(LEFT, PAGE_H - 19 * mm, PAGE_W - RIGHT, PAGE_H - 19 * mm)
    # footer
    canvas.line(LEFT, 12 * mm, PAGE_W - RIGHT, 12 * mm)
    canvas.setFillColor(MUTED)
    canvas.setFont("PJS", 7)
    canvas.drawString(LEFT, 7 * mm, "COY-Q4AFLVD  ·  utilities.mw  ·  Confidential")
    canvas.drawCentredString(PAGE_W / 2, 7 * mm, "Loan pack  ·  August 2026")
    canvas.setFillColor(TEAL)
    canvas.setFont("PJS-Sem", 7.5)
    canvas.drawRightString(PAGE_W - RIGHT, 7 * mm, f"{doc.page}")
    canvas.restoreState()


def cover_page(canvas, doc, meta: dict):
    canvas.saveState()
    canvas.setFillColor(DEEP)
    canvas.rect(0, 0, PAGE_W, PAGE_H, fill=1, stroke=0)
    canvas.setFillColor(MINT)
    canvas.rect(0, 0, 8, PAGE_H, fill=1, stroke=0)
    canvas.rect(0, PAGE_H - 10, PAGE_W, 10, fill=1, stroke=0)
    # large faded bolt via icon
    try:
        canvas.drawImage(
            str(LOGOS / "smartpay-icon-1024.png"),
            PAGE_W - 92 * mm, PAGE_H - 92 * mm,
            width=70 * mm, height=70 * mm, mask="auto",
        )
    except Exception:
        pass
    try:
        canvas.drawImage(
            str(LOGOS / "smartpay-lockup-dark.png"),
            18 * mm, PAGE_H - 48 * mm,
            width=92 * mm, height=28 * mm, mask="auto",
        )
    except Exception:
        pass
    canvas.setFillColor(MINT)
    canvas.setFont("PJS-Sem", 9)
    canvas.drawString(18 * mm, PAGE_H - 62 * mm, meta.get("kicker", "CONFIDENTIAL  ·  AUGUST 2026").upper())
    canvas.setFillColor(white)
    canvas.setFont("PJS-XBold", 26)
    # wrap title manually
    title = meta["title"]
    y = PAGE_H - 78 * mm
    for line in title.split("\n"):
        canvas.drawString(18 * mm, y, line)
        y -= 11 * mm
    canvas.setFillColor(MINT)
    canvas.setFont("PJS", 11)
    for line in meta.get("subtitle", "").split("\n"):
        canvas.drawString(18 * mm, y, line)
        y -= 6 * mm
    canvas.setFillColor(HexColor("#95B4B0"))
    canvas.setFont("PJS", 8.5)
    y = 28 * mm
    lines = [
        "SMARTPAY UTILITIES LIMITED",
        "Company no. COY-Q4AFLVD  ·  Private company limited by shares",
        "Lilongwe, Malawi  ·  utilities.mw  ·  support@utilities.mw",
        "Applicant: Bilal Luwemba, Director & CEO",
        meta.get("doc_id", ""),
    ]
    for line in lines:
        canvas.drawString(18 * mm, y, line)
        y -= 4.2 * mm
    canvas.restoreState()


def make_doc(path: Path, title: str, running: str, meta: dict, story: list) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)

    def later(c, d):
        header_footer(c, d, running)

    def first(c, d):
        cover_page(c, d, meta)

    doc = BaseDocTemplate(
        str(path),
        pagesize=A4,
        leftMargin=LEFT,
        rightMargin=RIGHT,
        topMargin=24 * mm,
        bottomMargin=16 * mm,
        title=title,
        author="SmartPay Utilities Limited",
        subject=running,
    )
    cover_frame = Frame(0, 0, PAGE_W, PAGE_H, id="cover")
    body_frame = Frame(LEFT, 14 * mm, PAGE_W - LEFT - RIGHT, PAGE_H - 40 * mm, id="body")
    doc.addPageTemplates(
        [
            PageTemplate(id="cover", frames=cover_frame, onPage=first),
            PageTemplate(id="body", frames=body_frame, onPage=later),
        ]
    )
    doc.build(story)


def P(text, style="body"):
    return Paragraph(text, S[style])


def bullets(items: list[str]):
    from reportlab.platypus import KeepTogether
    flow = []
    for i in items:
        flow.append(Paragraph(f"•  {i}", S["bullet"]))
    flow.append(Spacer(1, 4))
    return KeepTogether(flow)


def kpi_row(pairs: list[tuple[str, str]], width: float):
    n = len(pairs)
    col = width / n
    data = []
    row1, row2 = [], []
    for k, v in pairs:
        row1.append(Paragraph(k.upper(), S["kicker"]))
        row2.append(Paragraph(v, ParagraphStyle("kpi", fontName="PJS-XBold", fontSize=11, leading=14, textColor=DEEP)))
    t = Table([row1, row2], colWidths=[col] * n)
    t.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, -1), HexColor("#EDF7F6")),
                ("BOX", (0, 0), (-1, -1), 0.4, BORDER),
                ("INNERGRID", (0, 0), (-1, -1), 0.3, BORDER),
                ("LEFTPADDING", (0, 0), (-1, -1), 8),
                ("RIGHTPADDING", (0, 0), (-1, -1), 8),
                ("TOPPADDING", (0, 0), (-1, -1), 6),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 7),
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
            ]
        )
    )
    return t


def branded_table(headers, rows, col_widths):
    head = [Paragraph(h, S["table_h"]) for h in headers]
    body = [[Paragraph(str(c), S["table"]) for c in r] for r in rows]
    t = Table([head] + body, colWidths=col_widths, repeatRows=1)
    cmds = [
        ("BACKGROUND", (0, 0), (-1, 0), MINT),
        ("TEXTCOLOR", (0, 0), (-1, 0), DEEP),
        ("FONTNAME", (0, 0), (-1, 0), "PJS-Sem"),
        ("GRID", (0, 0), (-1, -1), 0.3, BORDER),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("LEFTPADDING", (0, 0), (-1, -1), 5),
        ("RIGHTPADDING", (0, 0), (-1, -1), 5),
        ("TOPPADDING", (0, 0), (-1, -1), 4),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
        ("BACKGROUND", (0, 1), (-1, -1), white),
    ]
    for i in range(1, len(body) + 1):
        if i % 2 == 0:
            cmds.append(("BACKGROUND", (0, i), (-1, i), PAPER))
    t.setStyle(TableStyle(cmds))
    return t


def figure(path: Path, caption: str, width: float):
    if not path.exists():
        return [P(f"[Missing figure: {path.name}]", "small")]
    img = Image(str(path), width=width, height=width * 0.48)
    # keep reasonable max height
    img._restrictSize(width, 95 * mm)
    return KeepTogether([img, P(caption, "caption")])


def hrule():
    return HRFlowable(width="100%", thickness=0.6, color=BORDER, spaceAfter=8, spaceBefore=2)
