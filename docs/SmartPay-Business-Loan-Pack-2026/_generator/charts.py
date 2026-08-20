#!/usr/bin/env python3
"""Well-labelled SmartPay charts for the 2026 loan pack."""
from __future__ import annotations

from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch, FancyArrowPatch, Circle, Rectangle
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
IMG = ROOT / "images"
FONTS = Path(__file__).resolve().parent / "fonts"

DEEP = "#0F2E2B"
TEAL = "#226D64"
MINT = "#99E1D9"
MUTED = "#5B716E"
GOLD = "#F59E0B"
BLUE = "#3B82F6"
PURPLE = "#8B5CF6"
PAPER = "#F5F9F9"
WHITE = "#FFFFFF"
CORAL = "#B91C1C"

plt.rcParams.update(
    {
        "font.family": "sans-serif",
        "font.sans-serif": ["Plus Jakarta Sans", "Arial", "Helvetica", "DejaVu Sans"],
        "axes.edgecolor": "#D5E8E5",
        "axes.labelcolor": DEEP,
        "xtick.color": MUTED,
        "ytick.color": MUTED,
        "text.color": DEEP,
        "figure.facecolor": WHITE,
        "axes.facecolor": WHITE,
        "axes.titleweight": "bold",
        "axes.titlesize": 13,
        "axes.labelsize": 10,
    }
)


def _save(fig, name: str) -> None:
    fig.tight_layout()
    p = IMG / name
    fig.savefig(p, dpi=180, bbox_inches="tight", facecolor=WHITE)
    plt.close(fig)
    print("chart", p)


def chart_gmv_revenue(model) -> None:
    months = list(range(1, 49))
    gmv = [r["gmv"] / 1e6 for r in model]
    rev = [r["rev"] / 1e6 for r in model]
    fig, ax = plt.subplots(figsize=(10.2, 4.6))
    ax.fill_between(months, gmv, color=MINT, alpha=0.55, label="Gross merchandise value (GMV)")
    ax.plot(months, gmv, color=TEAL, lw=2.2)
    ax.plot(months, rev, color=DEEP, lw=2.4, label="Net operating revenue")
    ax.set_xlabel("Month after disbursement")
    ax.set_ylabel("MWK million")
    ax.set_title("Figure 1 — 48-month GMV and net revenue (base case)")
    ax.legend(frameon=False, loc="upper left")
    ax.axvline(6, color=GOLD, ls="--", lw=1, alpha=0.8)
    ax.text(6.4, max(gmv) * 0.72, "Grace ends\n(amortisation starts)", color=GOLD, fontsize=8)
    ax.set_xlim(1, 48)
    ax.grid(axis="y", color="#EDF7F6")
    _save(fig, "fig-gmv-revenue.png")


def chart_use_of_funds() -> None:
    labels = [
        "Team & payroll (12–18 mo)",
        "Marketing & acquisition",
        "Payment float / working capital",
        "App Store, Play, Apple Pay, Google Pay",
        "Cloud, compliance, insurance",
        "Contingency",
    ]
    values = [24.0, 22.0, 25.0, 5.0, 12.0, 7.0]
    colors = [TEAL, GOLD, BLUE, MINT, PURPLE, MUTED]
    fig, ax = plt.subplots(figsize=(8.6, 5.0))
    wedges, *_ = ax.pie(
        values,
        colors=colors,
        startangle=90,
        wedgeprops=dict(width=0.46, edgecolor="white", linewidth=2),
    )
    ax.legend(
        wedges,
        [f"{l}  —  MWK {v:.1f}m" for l, v in zip(labels, values)],
        loc="center left",
        bbox_to_anchor=(1.0, 0.5),
        frameon=False,
        fontsize=9,
    )
    ax.set_title("Figure 2 — Use of MWK 95 million loan proceeds")
    ax.text(0, 0, "MWK\n95m", ha="center", va="center", fontsize=14, fontweight="bold", color=DEEP)
    _save(fig, "fig-use-of-funds.png")


def chart_cash() -> None:
    # filled later from model file via generate
    pass


def chart_cash_from(model) -> None:
    months = [r["m"] for r in model]
    close = [r["close"] / 1e6 for r in model]
    fig, ax = plt.subplots(figsize=(10.2, 4.4))
    ax.fill_between(months, close, color=MINT, alpha=0.5)
    ax.plot(months, close, color=TEAL, lw=2.3)
    ax.set_xlabel("Month")
    ax.set_ylabel("Closing cash (MWK million)")
    ax.set_title("Figure 3 — Projected closing cash (loan + operations, base case)")
    ax.grid(axis="y", color="#EDF7F6")
    ax.set_xlim(1, 48)
    _save(fig, "fig-cash.png")


def chart_opex_mix(model) -> None:
    m12 = model[11]
    m24 = model[23]
    cats = ["Payroll", "Marketing", "Debt service", "Other opex"]
    y1 = [m12["payroll"] / 1e6, m12["mkt"] / 1e6, m12["debt"] / 1e6, m12["other"] / 1e6]
    y2 = [m24["payroll"] / 1e6, m24["mkt"] / 1e6, m24["debt"] / 1e6, m24["other"] / 1e6]
    x = np.arange(len(cats))
    w = 0.36
    fig, ax = plt.subplots(figsize=(8.8, 4.6))
    ax.bar(x - w / 2, y1, w, color=TEAL, label="Month 12")
    ax.bar(x + w / 2, y2, w, color=MINT, label="Month 24")
    ax.set_xticks(x)
    ax.set_xticklabels(cats)
    ax.set_ylabel("MWK million / month")
    ax.set_title("Figure 4 — Monthly cost structure, month 12 vs month 24")
    ax.legend(frameon=False)
    ax.grid(axis="y", color="#EDF7F6")
    _save(fig, "fig-opex.png")


def diagram_payment_flow() -> None:
    fig, ax = plt.subplots(figsize=(10.4, 4.8))
    ax.set_xlim(0, 12)
    ax.set_ylim(0, 6)
    ax.axis("off")
    ax.set_title("Figure 5 — Utility payment path (customer → token / receipt)", loc="left", pad=12)

    boxes = [
        (0.3, 2.3, "Customer\n(app / web)", MINT),
        (3.0, 2.3, "SmartPay\nwallet & PIN", TEAL),
        (5.7, 2.3, "PayChangu\nrail", "#1565C0"),
        (8.5, 3.6, "ESCOM\nelectricity", GOLD),
        (8.5, 2.3, "Water boards\nLWB · BWB · NRWB", BLUE),
        (8.5, 1.0, "DStv / GOtv\nMRA tax", PURPLE),
    ]
    for x, y, t, c in boxes:
        ax.add_patch(
            FancyBboxPatch((x, y), 2.1, 1.15, boxstyle="round,pad=0.04,rounding_size=0.15",
                           facecolor=c, edgecolor="none", alpha=0.9)
        )
        color = WHITE if c not in (MINT, GOLD) else DEEP
        ax.text(x + 1.05, y + 0.58, t, ha="center", va="center", fontsize=8.5, color=color, fontweight="bold")
    for x in (2.4, 5.1, 7.8):
        ax.annotate("", xy=(x + 0.55, 2.85), xytext=(x, 2.85),
                    arrowprops=dict(arrowstyle="->", color=DEEP, lw=1.6))
    ax.annotate("", xy=(8.5, 3.6), xytext=(7.8, 2.95),
                arrowprops=dict(arrowstyle="->", color=DEEP, lw=1.2))
    ax.annotate("", xy=(8.5, 1.9), xytext=(7.8, 2.7),
                arrowprops=dict(arrowstyle="->", color=DEEP, lw=1.2))
    ax.text(6.0, 0.25, "Return path: token / receipt → SmartPay history → customer phone (typically < 30 seconds for prepaid electricity).",
            fontsize=8, color=MUTED)
    _save(fig, "fig-payment-flow.png")


def diagram_org() -> None:
    fig, ax = plt.subplots(figsize=(10.4, 5.6))
    ax.set_xlim(0, 12)
    ax.set_ylim(0, 8)
    ax.axis("off")
    ax.set_title("Figure 6 — Organisation at full Year-1 headcount (12 people)", loc="left")

    def box(x, y, w, h, title, sub, fill):
        ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0.03,rounding_size=0.12",
                                    facecolor=fill, edgecolor="none"))
        tc = DEEP if fill in (MINT, GOLD, WHITE, PAPER) else WHITE
        ax.text(x + w / 2, y + h * 0.62, title, ha="center", va="center", fontsize=8.5, fontweight="bold", color=tc)
        ax.text(x + w / 2, y + h * 0.28, sub, ha="center", va="center", fontsize=7, color=tc)

    box(4.1, 6.4, 3.8, 1.15, "Board / Shareholder", "Bilal Luwemba  ·  SMARTPAY UTILITIES LIMITED", DEEP)
    box(4.1, 4.7, 3.8, 1.15, "Chief Executive Officer", "Bilal Luwemba  ·  strategy, capital, partners", TEAL)
    box(0.4, 2.6, 3.5, 1.2, "Chief Technology Officer", "Hire  ·  product & rails", TEAL)
    box(4.25, 2.6, 3.5, 1.2, "Finance & Compliance", "Hire  ·  books, AML, loan reporting", MINT)
    box(8.1, 2.6, 3.5, 1.2, "Growth Lead", "Hire  ·  performance marketing & ASO", GOLD)
    box(0.4, 0.5, 3.5, 1.15, "Customer Success", "Hire  ·  WhatsApp, tickets, KYC help", BLUE)
    box(4.25, 0.5, 3.5, 1.15, "Ops / Agent Manager", "Hire  ·  Lilongwe & Blantyre agents", PURPLE)
    box(8.1, 0.5, 3.5, 1.15, "Field agents (6)", "3 cities  ·  retainer + commission", MUTED)
    for x in (2.15, 6.0, 9.85):
        ax.plot([6.0, x], [4.7, 3.8], color=DEEP, lw=1)
    for x in (2.15, 6.0, 9.85):
        ax.plot([x, x], [2.6, 1.65], color=DEEP, lw=1)
    _save(fig, "fig-org-chart.png")


def diagram_stores() -> None:
    fig, ax = plt.subplots(figsize=(10.4, 5.2))
    ax.set_xlim(0, 12)
    ax.set_ylim(0, 7)
    ax.axis("off")
    ax.set_title("Figure 7 — Apple and Google path to public availability & payments", loc="left")

    def box(x, y, w, h, t, c):
        ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0.03,rounding_size=0.12",
                                    facecolor=c, edgecolor="none"))
        tc = DEEP if c in (MINT, GOLD) else WHITE
        ax.text(x + w / 2, y + h / 2, t, ha="center", va="center", fontsize=8, fontweight="bold", color=tc, wrap=True)

    box(0.3, 5.2, 3.5, 1.2, "Apple Developer Program\nUSD 99 / year", DEEP)
    box(4.25, 5.2, 3.5, 1.2, "Google Play Console\nUSD 25 one-time", TEAL)
    box(8.2, 5.2, 3.5, 1.2, "Store listings + review\nfinance / data-safety forms", GOLD)
    box(0.3, 3.0, 3.5, 1.3, "Apple Pay\n(iOS checkout, cards)", "#1D1D1F")
    box(4.25, 3.0, 3.5, 1.3, "Google Pay / Play Billing\n(where policy requires IAP)", "#1A73E8")
    box(8.2, 3.0, 3.5, 1.3, "PayChangu + mobile money\n(real-world utility bills)", MINT)
    box(2.0, 0.7, 8.0, 1.4, "Policy split: electricity, water, TV and tax are real-world services — billed via PayChangu.\nPremium in-app features (if sold as digital) use Apple IAP / Play Billing. Utility GMV is not routed through the 15–30% store tax.",
        PAPER)
    ax.annotate("", xy=(4.25, 5.8), xytext=(3.8, 5.8), arrowprops=dict(arrowstyle="->", color=DEEP))
    ax.annotate("", xy=(8.2, 5.8), xytext=(7.75, 5.8), arrowprops=dict(arrowstyle="->", color=DEEP))
    _save(fig, "fig-apple-google.png")


def diagram_funnel() -> None:
    fig, ax = plt.subplots(figsize=(9.6, 4.8))
    ax.set_xlim(0, 10)
    ax.set_ylim(0, 6)
    ax.axis("off")
    ax.set_title("Figure 8 — Malawi household utility market funnel (illustrative)", loc="left")
    layers = [
        (1.0, 4.6, 8.0, 0.85, "National households with mobile money access  ·  ~4.5m+", MINT),
        (1.6, 3.5, 6.8, 0.85, "ESCOM / water / pay-TV paying households  ·  ~1.2m addressable", TEAL),
        (2.2, 2.4, 5.6, 0.85, "Smartphone users who will install a bill app  ·  ~450k", GOLD),
        (2.9, 1.3, 4.2, 0.85, "SmartPay 36-month target active payers  ·  80k", DEEP),
        (3.5, 0.25, 3.0, 0.75, "Year-1 active  ·  12k", PURPLE),
    ]
    for x, y, w, h, t, c in layers:
        ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0.02,rounding_size=0.1",
                                    facecolor=c, edgecolor="white", linewidth=1.5))
        tc = DEEP if c in (MINT, GOLD) else WHITE
        ax.text(x + w / 2, y + h / 2, t, ha="center", va="center", fontsize=8, color=tc, fontweight="bold")
    _save(fig, "fig-market-funnel.png")


def diagram_journey() -> None:
    fig, ax = plt.subplots(figsize=(10.4, 3.8))
    ax.set_xlim(0, 12)
    ax.set_ylim(0, 4)
    ax.axis("off")
    ax.set_title("Figure 9 — Customer journey from first bill to habit", loc="left")
    steps = [
        "Discover\nWhatsApp / radio\n/ App Store",
        "Install &\nKYC-lite\nPIN + OTP",
        "Save meter\n& first token",
        "Wallet +\nApple/Google Pay\nor mobile money",
        "Repeat &\nrefer\n(rewards)",
    ]
    colors = [MINT, TEAL, GOLD, BLUE, DEEP]
    for i, (s, c) in enumerate(zip(steps, colors)):
        x = 0.4 + i * 2.3
        ax.add_patch(FancyBboxPatch((x, 1.1), 2.05, 2.1, boxstyle="round,pad=0.04,rounding_size=0.14",
                                    facecolor=c, edgecolor="none"))
        tc = DEEP if c in (MINT, GOLD) else WHITE
        ax.text(x + 1.02, 2.15, s, ha="center", va="center", fontsize=8.2, color=tc, fontweight="bold")
        ax.text(x + 1.02, 0.55, f"Step {i+1}", ha="center", fontsize=8, color=MUTED)
        if i < 4:
            ax.annotate("", xy=(x + 2.22, 2.15), xytext=(x + 2.05, 2.15),
                        arrowprops=dict(arrowstyle="->", color=DEEP, lw=1.4))
    _save(fig, "fig-journey.png")


def diagram_cities() -> None:
    fig, ax = plt.subplots(figsize=(9.2, 5.0))
    ax.set_xlim(0, 8)
    ax.set_ylim(0, 10)
    ax.axis("off")
    ax.set_title("Figure 10 — Geographic rollout (Malawi)", loc="left")
    # schematic, not a political map
    ax.add_patch(FancyBboxPatch((2.6, 0.6), 2.8, 8.6, boxstyle="round,pad=0.02,rounding_size=0.4",
                                facecolor="#EDF7F6", edgecolor=TEAL, lw=1.5))
    cities = [
        (4.0, 8.0, "Mzuzu", "Phase 3  ·  Month 18+", GOLD),
        (4.0, 5.2, "Lilongwe", "Phase 1  ·  HQ, Month 0", TEAL),
        (4.0, 2.2, "Blantyre", "Phase 2  ·  Month 8", BLUE),
    ]
    for x, y, name, sub, c in cities:
        ax.add_patch(Circle((x, y), 0.28, color=c))
        ax.text(x + 0.5, y + 0.12, name, fontsize=11, fontweight="bold", color=DEEP, va="center")
        ax.text(x + 0.5, y - 0.22, sub, fontsize=8, color=MUTED, va="center")
    ax.plot([4.0, 4.0], [7.72, 5.48], color=DEEP, lw=1.2, ls="--")
    ax.plot([4.0, 4.0], [4.92, 2.48], color=DEEP, lw=1.2, ls="--")
    ax.text(1.0, 9.3, "North", fontsize=8, color=MUTED)
    ax.text(1.0, 5.2, "Central", fontsize=8, color=MUTED)
    ax.text(1.0, 2.2, "South", fontsize=8, color=MUTED)
    _save(fig, "fig-rollout-map.png")


def build_model():
    loan = 95_000_000
    rate = 0.18
    r = rate / 12
    grace, term = 6, 48
    amort = term - grace
    io = loan * r
    pay = loan * r / (1 - (1 + r) ** -amort)
    owner = 5_000_000
    rows = []
    bal = 0.0
    for m in range(1, term + 1):
        if m <= 10:
            txns = round(1000 * (1.23 ** (m - 1)))
        elif m <= 24:
            txns = round(1000 * (1.23 ** 9) * (1.11 ** (m - 10)))
        else:
            txns = round(1000 * (1.23 ** 9) * (1.11 ** 14) * (1.055 ** (m - 24)))
        avg = 8200
        gmv = txns * avg
        net = gmv * 0.030
        corps = 0 if m < 2 else min(120, 8 + (m - 2) * 4) * 24000
        rev = net + corps
        if m < 3:
            payroll = 900_000
        elif m < 6:
            payroll = 1_600_000
        elif m < 12:
            payroll = 2_400_000
        elif m < 20:
            payroll = 3_200_000
        else:
            payroll = 4_000_000
        mkt = 1_800_000 if m <= 6 else (1_000_000 if m <= 14 else 450_000)
        rent = 250_000 if m < 12 else 420_000
        cloud = 120_000 + m * 6000
        ops = 250_000
        other = rent + cloud + ops
        opex = payroll + mkt + other
        debt = io if m <= grace else pay
        inflow = (loan if m == 1 else 0) + (owner if m == 1 else 0) + rev
        netcf = inflow - opex - debt
        bal += netcf
        rows.append(
            dict(
                m=m, txns=txns, gmv=gmv, net=net, corps=corps, rev=rev,
                payroll=payroll, mkt=mkt, other=other, opex=opex,
                debt=debt, netcf=netcf, close=bal, io=io, pay=pay, loan=loan, owner=owner,
            )
        )
    return rows


def main() -> None:
    IMG.mkdir(parents=True, exist_ok=True)
    model = build_model()
    chart_gmv_revenue(model)
    chart_use_of_funds()
    chart_cash_from(model)
    chart_opex_mix(model)
    diagram_payment_flow()
    diagram_org()
    diagram_stores()
    diagram_funnel()
    diagram_journey()
    diagram_cities()
    import json
    (Path(__file__).resolve().parent / "model.json").write_text(
        json.dumps(
            {
                "loan": model[0]["loan"],
                "owner": model[0]["owner"],
                "io": model[0]["io"],
                "pay": model[0]["pay"],
                "rows": model,
            }
        ),
        encoding="utf-8",
    )
    print("model months", len(model), "close48", round(model[-1]["close"]))


if __name__ == "__main__":
    main()
