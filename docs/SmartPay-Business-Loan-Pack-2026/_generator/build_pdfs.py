#!/usr/bin/env python3
"""Build the SmartPay 2026 business-plan and loan PDF pack."""
from __future__ import annotations

import json
from pathlib import Path

from reportlab.lib.units import mm
from reportlab.platypus import NextPageTemplate, FrameBreak, PageBreak, Spacer, Image, KeepTogether, Paragraph

from pdf_kit import (
    ROOT, LOGOS, IMAGES, PAGE_W, LEFT, RIGHT, S,
    P, bullets, kpi_row, branded_table, figure, hrule, Callout, AccentBar,
    make_doc,
)

CONTENT_W = PAGE_W - LEFT - RIGHT
G = Path(__file__).resolve().parent


def model():
    return json.loads((G / "model.json").read_text())


def money(n: float) -> str:
    return f"MWK {n:,.0f}"


def mill(n: float) -> str:
    return f"MWK {n/1e6:.2f} million"


def start():
    return [NextPageTemplate("body"), FrameBreak()]


def toc(entries):
    rows = [[e[0], e[1]] for e in entries]
    return branded_table(["Section", "Focus"], rows, [55 * mm, CONTENT_W - 55 * mm])


def photo(name, caption, h=62 * mm):
    p = IMAGES / name
    if not p.exists():
        return [P(caption, "caption")]
    im = Image(str(p), width=CONTENT_W, height=h)
    im._restrictSize(CONTENT_W, h)
    return KeepTogether([im, P(caption, "caption")])


def build_business_plan(m):
    rows = m["rows"]
    r12, r24, r48 = rows[11], rows[23], rows[47]
    meta = {
        "kicker": "Confidential  ·  Comprehensive business plan  ·  August 2026",
        "title": "Business Plan\n2026–2030",
        "subtitle": "Utility payments for Malawi, delivered as a\nmobile-first product on Apple and Google.",
        "doc_id": "Document 01  ·  Core pack",
    }
    story = start()
    story += [
        P("01  ·  BUSINESS PLAN", "kicker"),
        P("SmartPay Utilities Limited", "h1"),
        AccentBar(),
        Spacer(1, 4),
        kpi_row(
            [
                ("Loan asked", money(m["loan"])),
                ("Term / grace", "48 months / 6"),
                ("Paid-up capital", money(m["owner"])),
                ("Year-4 GMV run-rate", mill(r48["gmv"])),
            ],
            CONTENT_W,
        ),
        Spacer(1, 8),
        P("1. Executive summary", "h1"),
        P(
            "Malawian households and landlords still buy electricity tokens, settle water bills, and renew pay-TV "
            "across fragmented queues, USSD menus, and agent kiosks. SmartPay Utilities Limited (“SmartPay”) is a "
            "registered private company (COY-Q4AFLVD) that already operates a live product — Flutter iOS/Android app, "
            "web at utilities.mw, PayChangu rails, wallet, rewards, organisation (bulk) payments, and PIN/biometric "
            "security. The next constraint is not software. It is distribution, float, people, and store-grade payment "
            "acceptance so the product can sit next to Airtel Money and bank apps on every smartphone in Lilongwe, "
            "Blantyre, and Mzuzu.",
        ),
        P(
            "This plan asks a lender to finance that scale-up with a <b>MWK 95,000,000</b> business loan over "
            "<b>48 months</b>, including a <b>six-month interest-only grace</b>. Indicative pricing used for "
            "serviceability is <b>18% per annum reducing balance</b> (MWK 450,000 interest-only, then about "
            f"<b>{money(m['pay'])}</b> amortising). Final rate, fees, and security are for the lender’s credit "
            "committee. Paid-up share capital of MWK 5,000,000 is already in the memorandum of association. "
            "The product, brand, and company are the sponsor’s equity contribution in kind.",
        ),
        Callout(
            "What SmartPay aims to achieve",
            "Make paying for power, water, television, and tax in Malawi as ordinary as sending mobile money — "
            "from an app that is listed on the App Store and Google Play, that accepts Apple Pay and Google Pay "
            "where those wallets exist, and that still works for the majority who pay with Airtel Money, TNM Mpamba, "
            "cards, and bank transfer via PayChangu. Within 36 months: 100,000 active paying customers, national "
            "coverage of the three main cities, and a cash-generative utility-payments franchise that can service "
            "and retire this facility from operating cash flow.",
            CONTENT_W,
        ),
        Spacer(1, 6),
        photo("photo-household-payment.jpg",
              "Picture 1 — The job to be done: a household settling power at the meter, from a phone, without a queue."),
        P("2. Company", "h1"),
        branded_table(
            ["Item", "Detail"],
            [
                ["Legal name", "SMARTPAY UTILITIES LIMITED"],
                ["Registration", "COY-Q4AFLVD  ·  Companies Act 2013  ·  private company limited by shares"],
                ["Authorised / paid-up capital", "MWK 5,000,000  ·  subscriber: Bilal Luwemba"],
                ["Registered focus", "Unrestricted objects; trading as a digital utility-payments company"],
                ["Trading names", "SmartPay  ·  SmartPay Utilities  ·  utilities.mw"],
                ["Headquarters", "Lilongwe, Malawi"],
                ["Director & CEO", "Bilal Luwemba  ·  +265 984 664 723  ·   bilallevyluwemba@gmail.com"],
                ["Technology lead", "Chief Technology Officer — to be hired (Month 1)"],
                ["Public site / app ID", "https://utilities.mw  ·  com.smartpay.myutilities"],
                ["Support", "support@utilities.mw  ·  WhatsApp +265 994 123 079"],
            ],
            [48 * mm, CONTENT_W - 48 * mm],
        ),
        P("3. The problem", "h1"),
        P(
            "Utility payment in Malawi is a high-frequency, low-delight chore. Prepaid electricity fails when the "
            "token vendor is closed. Water arrears accumulate because bills are paper-first. Landlords juggle many "
            "meters. SMEs send a runner with cash. Every extra step leaks time, cash, and trust. Mobile money solved "
            "P2P transfers; it did not assemble a dedicated utility operating system with saved meters, receipts, "
            "split bills, corporate cheques, low-balance alerts, and an audit trail.",
        ),
        bullets([
            "Fragmented providers: ESCOM, Lilongwe / Blantyre / Northern Region Water Boards, DStv, GOtv, StarTimes, MRA.",
            "High cash handling and agent mark-ups on tokens, especially outside city centres.",
            "No single ledger for a family, a rental book, or a small shop’s monthly utilities.",
            "App-store absence: competitors that are USSD-only will not win iPhone users or diaspora-funded households.",
        ]),
        figure(IMAGES / "fig-market-funnel.png",
               "Figure 8 — Addressable demand is a funnel, not “all of Malawi”. SmartPay targets smartphone utility payers first.",
               CONTENT_W),
        P("4. The solution", "h1"),
        P(
            "SmartPay is a multi-language (English / Chichewa) fintech application for utility payments, TV "
            "subscriptions, meter monitoring, wallets, rewards, QR, scheduling, split bills, and organisation-level "
            "bulk pay. Live rails today run through PayChangu. The Flutter client is the product customers will "
            "download from Apple and Google once developer programmes, listings, and payment entitlements are funded.",
        ),
        figure(IMAGES / "fig-payment-flow.png",
               "Figure 5 — Labelled payment path. Prepaid electricity tokens typically return to the phone in about 30 seconds.",
               CONTENT_W),
        photo("photo-app-phone.jpg",
              "Picture 2 — Product surface: wallet, meters, and a mint identity that matches the 2026 SmartPay look."),
        P("4.1 Products and revenue", "h2"),
        branded_table(
            ["Line", "How it works", "How we earn"],
            [
                ["Utility fulfilment", "ESCOM tokens; LWB / BWB / NRWB; DStv / GOtv / StarTimes; MRA", "Customer-facing platform fee (~4%); net ~3% after rails"],
                ["Wallet", "Top-up, instant bill pay, P2P between users", "Fee on top-up / transfer"],
                ["Organisations", "Bulk meters, cheque workflow, multi-user access", "Monthly subscription + volume fee"],
                ["Value-added", "Alerts, auto-pay, insights, split bills, QR, rewards", "Retention (lowers CAC) and optional premium"],
            ],
            [38 * mm, 75 * mm, CONTENT_W - 113 * mm],
        ),
        P("5. Market and competition", "h1"),
        P(
            "Malawi’s payments market is mobile-money native. That is an advantage: customers already trust phones "
            "with cash. Direct substitutes are vendor kiosks, bank bill-pay, and super-app mini-programs. SmartPay "
            "does not try to become a bank. It wins as the <b>utility specialist</b> — saved meters, token history, "
            "landlord books, and bilingual support — distributed through App Store and Play, which kiosks cannot copy.",
        ),
        branded_table(
            ["Competing option", "Strength", "Gap SmartPay exploits"],
            [
                ["ESCOM / water board halls", "Official, trusted", "Queues, hours, no household ledger"],
                ["Airtel Money / TNM bill pay", "Ubiquitous float", "Generic UX, weak organisation tools"],
                ["Bank apps", "Cards and credit", "Not built for prepaid tokens or agents"],
                ["Informal vendors", "Last-mile cash", "Price opacity, no receipt integrity"],
            ],
            [42 * mm, 48 * mm, CONTENT_W - 90 * mm],
        ),
        figure(IMAGES / "fig-rollout-map.png",
               "Figure 10 — Geographic sequence: Lilongwe HQ (phase 1), Blantyre (phase 2), Mzuzu (phase 3).",
               CONTENT_W),
        P("6. Marketing (summary — full plan in Document 03)", "h1"),
        P(
            "Distribution is the loan’s commercial engine. Spend is concentrated on WhatsApp communities, Chichewa "
            "radio in the Central Region, landlord associations, SME shop-owner networks, and App Store / Play "
            "optimisation once listings go live. Field agents onboard meters in person for the first 90 days in "
            "each city. Referral rewards (MWK 500 equivalent in points) turn customers into a cheap acquisition channel.",
        ),
        figure(IMAGES / "fig-journey.png",
               "Figure 9 — Five-step journey from discovery to habit. Marketing owns steps 1–2; product owns 3–5.",
               CONTENT_W),
        photo("photo-sme-shop.jpg",
              "Picture 3 — SME segment: shop counters are where water and power bills pile up; SmartPay replaces the runner."),
        P("7. People (summary — full plan in Document 04)", "h1"),
        P(
            "Year-1 operating model is twelve people (core eight plus six field agents), not a corporate pyramid. "
            "The founder covers CEO. Loan proceeds hire a Chief Technology Officer, Finance &amp; Compliance, Growth, "
            "Customer Success, an operations/agent manager, and agents in Lilongwe, Blantyre, and Mzuzu. Payroll "
            "scales only after volume appears (see cash-flow). This is deliberate: fintech failures in the region "
            "are usually overhead in search of a customer.",
        ),
        figure(IMAGES / "fig-org-chart.png",
               "Figure 6 — Organisation chart at authorised Year-1 headcount.",
               CONTENT_W),
        photo("photo-team-office.jpg",
              "Picture 4 — Working cadence: compact Lilongwe team, product and operations in the same room."),
        P("8. Apple, Google, and payments (summary — full plan in Document 05)", "h1"),
        P(
            "Public availability on iOS and Android is a core use of funds, not a vanity listing. Apple Developer "
            "Program (USD 99 / year), Google Play Console (USD 25 one-time), review screenshots, privacy nutrition "
            "labels, and finance-app declarations are budgeted. <b>Apple Pay</b> and <b>Google Pay</b> are added as "
            "checkout methods for carded and tourist/diaspora users. Utility bills are real-world services, so "
            "token GMV continues on PayChangu rather than through the 15–30% digital-goods store tax. In-app "
            "purchase / Play Billing is reserved for any purely digital extras.",
        ),
        figure(IMAGES / "fig-apple-google.png",
               "Figure 7 — Two tracks: store presence + wallet buttons, without putting ESCOM tokens through IAP.",
               CONTENT_W),
        P("9. Operations and technology", "h1"),
        bullets([
            "Client: Flutter (iOS, Android) with the 2026 mint/teal identity (#99E1D9 / #226D64 / #0F2E2B).",
            "Web: utilities.mw for account, privacy, terms, and deletion (store-review requirements).",
            "Backend: FastAPI services, wallet, providers, organisations, monitoring, automation.",
            "Data: encrypted fields for sensitive payment material; PIN and biometrics stay on-device.",
            "Providers: PayChangu for collection and bill fulfilment; ESCOM and water boards via biller APIs.",
            "Support: WhatsApp-first, bilingual, with written receipts for every successful fulfilment.",
        ]),
        P("10. Financial plan", "h1"),
        P(
            "Base case (Document 06) uses a 3.0% net take on GMV after rails, corporate subscriptions from month 2, "
            "and conservative payroll. Transaction count starts at 800 / month and compounds 22% monthly for ten "
            "months, then 10%, then 5%. Average ticket MWK 8,200. Grace-period cash is used to buy customers and "
            "float, not salaries that the volume cannot yet carry.",
        ),
        figure(IMAGES / "fig-gmv-revenue.png",
               "Figure 1 — GMV (area) versus net operating revenue (line). The gold marker is month 6, when amortisation begins.",
               CONTENT_W),
        figure(IMAGES / "fig-cash.png",
               "Figure 3 — Closing cash stays positive through the 48-month life in the base case, after debt service.",
               CONTENT_W),
        branded_table(
            ["Milestone", "Transactions / month", "GMV", "Net revenue", "Closing cash"],
            [
                ["Month 12", f"{r12['txns']:,}", mill(r12["gmv"]), mill(r12["rev"]), mill(r12["close"])],
                ["Month 24", f"{r24['txns']:,}", mill(r24["gmv"]), mill(r24["rev"]), mill(r24["close"])],
                ["Month 48", f"{rows[47]['txns']:,}", mill(r48["gmv"]), mill(r48["rev"]), mill(r48["close"])],
            ],
            [32 * mm, 40 * mm, 35 * mm, 35 * mm, CONTENT_W - 142 * mm],
        ),
        P("11. The loan and use of funds", "h1"),
        figure(IMAGES / "fig-use-of-funds.png",
               "Figure 2 — Proceeds map. Float and payroll are the two items that protect fulfilment integrity.",
               CONTENT_W),
        P(
            "Proceeds are ring-fenced: app-store and wallet work; national performance marketing; twelve to eighteen "
            "months of the hiring plan; PayChangu / provider float (MWK 25 million) so tokens never fail because "
            "SmartPay is empty; cloud, three-city operations, insurance, and compliance; about 7% contingency. "
            "Drawdown is proposed in two tranches (70% on facility signing and KYC, 30% when App Store and Play "
            "listings are submitted) so the lender can see progress.",
        ),
        P("12. Risks and mitigations", "h1"),
        branded_table(
            ["Risk", "Why it matters", "Mitigation"],
            [
                ["Provider / API outage", "Tokens fail, trust dies", "Multi-rail receipts, status page, manual fallback runbook"],
                ["Take-rate compression", "Rails or stores raise fees", "Corporate subscriptions; never put GMV through IAP"],
                ["Credit / float mismatch", "Cannot fulfil peaks", "MWK 25m working-capital sleeve; daily cash sweep"],
                ["Key-person", "Single director / CEO", "Documented runbooks; Finance and CTO hires own reporting and rails"],
                ["FX on Apple/Google fees", "USD invoices", "Budgeted MWK sleeve; annual Apple fee is small vs payroll"],
                ["Regulatory", "Payments / data", "Privacy pages live; RBM engagement via counsel as volume grows"],
            ],
            [38 * mm, 48 * mm, CONTENT_W - 86 * mm],
        ),
        P("13. Implementation (first 18 months)", "h1"),
        branded_table(
            ["Window", "Outcome the lender can inspect"],
            [
                ["Days 0–30", "Facility KYC; Apple &amp; Google developer accounts; hiring of CTO, Finance and Growth"],
                ["Days 31–90", "Store listings submitted; Apple Pay / Google Pay checkout design; Lilongwe agent cohort"],
                ["Months 4–6", "Public iOS + Android; radio/WhatsApp burst; grace-period interest serviced from cash"],
                ["Months 7–12", "Amortisation starts; Blantyre agents; ~8,000 monthly transactions in base case"],
                ["Months 13–18", "Mzuzu lightweight launch; organisation accounts; first independent review of books"],
            ],
            [32 * mm, CONTENT_W - 32 * mm],
        ),
        P("14. What this facility is for — and what it is not", "h1"),
        P(
            "The loan is working and expansion capital for a company that already exists, is registered, and has "
            "shipped software. It is not seed capital to discover whether Malawians pay electricity bills. They do. "
            "It is capital to put SmartPay where those bills already live: on the phone, in both official stores, "
            "with modern wallets, a small employed team, and enough float that a token never bounces.",
        ),
        P(
            "Prepared for confidential credit assessment, August 2026. Projections are a base case, not a guarantee. "
            "Rate indications are for modelling only and are subject to the lender’s current pricing.",
            "small",
        ),
    ]
    make_doc(ROOT / "01-Core" / "01-SmartPay-Business-Plan.pdf",
             "SmartPay Utilities Limited — Business Plan 2026",
             "Business Plan  ·  Document 01", meta, story)


def build_loan_app(m):
    meta = {
        "kicker": "Formal application  ·  August 2026",
        "title": "Business loan\napplication",
        "subtitle": "MWK 95,000,000  ·  48 months  ·  six-month grace\nCentered on the SmartPay business plan.",
        "doc_id": "Document 02  ·  Core pack",
    }
    story = start()
    story += [
        P("02  ·  LOAN APPLICATION", "kicker"),
        P("Application to the Credit Manager", "h1"),
        AccentBar(),
        P(
            "Date: 20 August 2026<br/>"
            "From: Bilal Luwemba, Director, SMARTPAY UTILITIES LIMITED (COY-Q4AFLVD)<br/>"
            "Lilongwe, Malawi  ·   bilallevyluwemba@gmail.com  ·  +265 984 664 723<br/>"
            "To: The Credit Manager  /  SME Banking  /  Development Finance desk",
            "small",
        ),
        P("Letter of application", "h2"),
        P(
            "I apply, on behalf of SmartPay Utilities Limited, for a business loan of <b>Malawi Kwacha ninety-five million "
            "(MWK 95,000,000)</b> to finance the scale-up described in Document 01 (Business Plan). The company is "
            "a private company limited by shares, with paid-up capital of MWK 5,000,000 subscribed by myself, and "
            "objects unrestricted under the Companies Act. We trade as a digital utility-payments business.",
        ),
        P(
            "SmartPay already has a working application (iOS/Android codebase, web, PayChangu integration, wallet, "
            "and organisation payments). What we now need is the capital to (a) list and maintain the app on the "
            "<b>Apple App Store</b> and <b>Google Play</b>, (b) enable <b>Apple Pay</b> and <b>Google Pay</b> beside "
            "mobile money, (c) employ the first professional team, (d) acquire customers in Lilongwe then Blantyre "
            "and Mzuzu, and (e) hold fulfilment float so electricity tokens and water payments do not fail at peak.",
        ),
        P(
            "This is the outcome we are borrowing toward: a Malawi-built company that becomes the default way "
            "households, landlords, and SMEs pay essential bills — visible in both global app stores, bilingual, "
            "receipted, and cash-generative enough to repay this facility from operations within the 48-month term.",
        ),
        kpi_row(
            [
                ("Amount", "MWK 95,000,000"),
                ("Tenor", "48 months"),
                ("Grace", "6 months I/O"),
                ("Indicative rate", "18% p.a. reducing"),
            ],
            CONTENT_W,
        ),
        Spacer(1, 8),
        P("Requested structure", "h2"),
        branded_table(
            ["Term", "Proposal (subject to credit)"],
            [
                ["Facility type", "Term loan  ·  business / SME  ·  MWK"],
                ["Amount", "MWK 95,000,000 (ninety-five million)"],
                ["Disbursement", "Tranche A 70% on satisfaction of conditions precedent; Tranche B 30% on store-listing evidence"],
                ["Grace", "Six months interest-only on reducing balance"],
                ["Amortisation", "Forty-two equal monthly instalments of principal and interest thereafter"],
                ["Modelled I/O payment", money(m["io"])],
                ["Modelled instalment", money(m["pay"])],
                ["Purpose", "App-store availability, Apple/Google payments, team, marketing, float, compliance"],
                ["Borrower", "SMARTPAY UTILITIES LIMITED"],
                ["Sponsor / guarantor (proposed)", "Bilal Luwemba, Director — personal guarantee to be discussed"],
                ["Security (proposed)", "Company assets, receivables, equipment, IP in the SmartPay software, director guarantee"],
                ["Reporting", "Monthly management accounts; quarterly covenant pack; annual independent review"],
            ],
            [48 * mm, CONTENT_W - 48 * mm],
        ),
        Callout(
            "Repayment capacity (base case)",
            f"Document 06 shows interest-only of {money(m['io'])} covered from opening cash and early revenue. "
            f"From month 7, the modelled instalment is {money(m['pay'])}. Month-12 net revenue is "
            f"{mill(m['rows'][11]['rev'])} with closing cash {mill(m['rows'][11]['close'])}. "
            f"Month-24 net revenue {mill(m['rows'][23]['rev'])}, closing cash {mill(m['rows'][23]['close'])}. "
            "Cash remains positive throughout the modelled term. These figures are projections, not covenants yet.",
            CONTENT_W,
        ),
        Spacer(1, 6),
        P("Use of proceeds (tied to the plan)", "h2"),
        branded_table(
            ["Sleeve", "MWK", "Tied outcome"],
            [
                ["Team and payroll (12–18 months)", "24,000,000", "Finance, Growth, CS, Ops, six agents — Document 04"],
                ["Marketing and acquisition", "22,000,000", "WhatsApp, radio, ASO, referrals — Document 03"],
                ["Payment float / working capital", "25,000,000", "Uninterrupted ESCOM / water fulfilment at scale"],
                ["Apple, Google, Pay wallets", "5,000,000", "Listings, review, Apple Pay, Google Pay — Document 05"],
                ["Cloud, compliance, insurance", "12,000,000", "Hosting, legal, cyber, three-city ops, D&amp;O"],
                ["Contingency (≈7%)", "7,000,000", "FX on USD store fees; overruns"],
                ["Total", "95,000,000", "See Document 07"],
            ],
            [55 * mm, 32 * mm, CONTENT_W - 87 * mm],
        ),
        P("Conditions we expect to satisfy", "h2"),
        bullets([
            "Certified copies of COY-Q4AFLVD incorporation pack (memorandum, articles, director ID).",
            "This application, business plan, cash-flow, and supporting pack.",
            "Bank account in the company name; mandate; tax registration as available.",
            "Evidence of live product (utilities.mw, app builds) and PayChangu merchant relationship.",
            "Personal KYC of the director; source-of-wealth for the MWK 5,000,000 capital.",
            "Insurance quotations for the operating period.",
        ]),
        P("Declaration", "h2"),
        P(
            "I declare that the information in this application and the accompanying pack is, to the best of my "
            "knowledge, true and complete. I understand that the lender may accept or decline the facility, set "
            "pricing, and require security after credit assessment. I am not asking the lender to approve on the "
            "basis of an oral rate. Projected cash flows are forward-looking and may differ from actual results.",
        ),
        Spacer(1, 14),
        P("_______________________________"),
        P("<b>Bilal Luwemba</b><br/>Director and Chief Executive Officer<br/>SMARTPAY UTILITIES LIMITED<br/>Lilongwe  ·  20 August 2026"),
    ]
    make_doc(ROOT / "01-Core" / "02-SmartPay-Loan-Application.pdf",
             "SmartPay Utilities Limited — Loan Application",
             "Loan Application  ·  Document 02", meta, story)


def build_marketing(m):
    meta = {
        "kicker": "Go-to-market  ·  August 2026",
        "title": "Marketing &\nacquisition plan",
        "subtitle": "How SmartPay becomes the default bill app\nin Lilongwe, then Blantyre, then Mzuzu.",
        "doc_id": "Document 03  ·  Go-to-market",
    }
    story = start()
    story += [
        P("03  ·  MARKETING PLAN", "kicker"),
        P("Positioning", "h1"),
        AccentBar(),
        P(
            "Brand promise: <i>Pay the house without leaving the house.</i> Personality: calm, mint, bilingual, "
            "fast. We do not shout “fintech revolution”. We show a token arriving before the kettle boils. The 2026 "
            "look (lightning bolt, #99E1D9, Plus Jakarta Sans) is already in the product; this plan funds the "
            "channels that put that look in front of paying customers.",
        ),
        kpi_row(
            [
                ("Budget (loan sleeve)", "MWK 22 million"),
                ("Year-1 active target", "20,000 payers"),
                ("Primary CAC ceiling", "MWK 1,800"),
                ("Referral reward", "MWK 500 equiv."),
            ],
            CONTENT_W,
        ),
        Spacer(1, 8),
        P("Audiences", "h2"),
        branded_table(
            ["Segment", "Job", "Message", "Channel"],
            [
                ["Urban households", "Buy ESCOM before lights die", "Token on your phone in seconds", "Play/App Store, WhatsApp, radio"],
                ["Landlords", "Many meters, one evening", "Organisation wallet + bulk pay", "Associations, agents, LinkedIn"],
                ["SME shops", "Stop sending a runner with cash", "Pay water &amp; power from the till phone", "Field agents, shop clusters"],
                ["Diaspora funders", "Pay mum’s bill from abroad", "Apple Pay / card via PayChangu", "App Store, Facebook MW groups"],
            ],
            [32 * mm, 42 * mm, 48 * mm, CONTENT_W - 122 * mm],
        ),
        figure(IMAGES / "fig-journey.png", "Figure 9 — Marketing owns discovery and install; product owns the rest.", CONTENT_W),
        P("Channel mix (Year 1)", "h2"),
        branded_table(
            ["Channel", "Share of 22m", "MWK", "What we buy"],
            [
                ["WhatsApp communities &amp; status ads", "22%", "4,840,000", "Landlord groups, church/savings groups, creative in Chichewa"],
                ["Radio (national + Central)", "18%", "3,960,000", "Drive-time 15\" spots, Chichewa, multi-city burst"],
                ["App Store / Play ASO + ads", "15%", "3,300,000", "Screenshots, UAC / Apple Search after listing"],
                ["Field agents (commission + kit)", "20%", "4,400,000", "Meter onboarding, QR stickers, shop visits"],
                ["Referrals &amp; rewards seed", "10%", "2,200,000", "MWK 500-equivalent points funded"],
                ["Content / PR / campus", "8%", "1,760,000", "MUBAS / UNIMA explainers; Nation / Times briefings"],
                ["Production &amp; design", "7%", "1,540,000", "Store screenshots, radio scripts, agent uniforms"],
            ],
            [48 * mm, 24 * mm, 28 * mm, CONTENT_W - 100 * mm],
        ),
        photo("photo-sme-shop.jpg", "Picture — Agent-led SME onboarding is cheaper than generic Facebook in month 1–4."),
        P("App Store and Play as marketing surfaces", "h2"),
        P(
            "Once Document 05 is executed, the stores are always-on billboards. Title, screenshots, and ratings "
            "are treated as media. Keywords: utilities, Malawi, ESCOM, electricity token, water bill, DStv, Lilongwe. "
            "We localise listing copy in English first, Chichewa subtitle second. Review responses within 24 hours.",
        ),
        P("90-day launch calendar", "h2"),
        branded_table(
            ["Days", "Action"],
            [
                ["1–15", "Creative in mint identity; agent scripts; WhatsApp business numbers; radio booking"],
                ["16–45", "Lilongwe landlord association nights; 20 shop-cluster visits/week; referral live in-app"],
                ["46–90", "Store live; search ads on brand + ESCOM; Blantyre recon; first 2,000 paying wallets"],
            ],
            [28 * mm, CONTENT_W - 28 * mm],
        ),
        P("KPIs the Growth Lead reports monthly", "h2"),
        bullets([
            "Install → KYC-lite completion ≥ 55%.",
            "First token within 48 hours of install ≥ 35%.",
            "90-day repeat pay ≥ 60%.",
            "Blended CAC versus LTV (12-month contribution after rails) ≥ 1 : 4.",
            "App Store / Play rating ≥ 4.4 after 200 reviews.",
        ]),
    ]
    make_doc(ROOT / "02-Go-To-Market" / "03-SmartPay-Marketing-Plan.pdf",
             "SmartPay — Marketing Plan", "Marketing Plan  ·  Document 03", meta, story)


def build_people(m):
    meta = {
        "kicker": "People  ·  August 2026",
        "title": "Employees &\norganisation",
        "subtitle": "Twelve seats, clear owners, payroll that\nonly grows with volume.",
        "doc_id": "Document 04  ·  Go-to-market",
    }
    story = start()
    story += [
        P("04  ·  PEOPLE AND ORGANISATION", "kicker"),
        P("Design principle", "h1"),
        AccentBar(),
        P(
            "SmartPay stays a small company on purpose. The loan funds roles that unlock revenue or protect the "
            "lender (finance, compliance, fulfilment). It does not fund a communications department. The founder already "
            "cover strategy and technology until the CTO hire is in post. New employees are hired against the org chart in Figure 6.",
        ),
        figure(IMAGES / "fig-org-chart.png", "Figure 6 — Year-1 authorised structure (12 people).", CONTENT_W),
        photo("photo-team-office.jpg", "Picture — Founder plus early hires share one Lilongwe operating room."),
        P("Role cards", "h2"),
        branded_table(
            ["Seat", "When", "Monthly (loaded, MWK)", "Outcome"],
            [
                ["CEO — Bilal Luwemba", "Now", "350,000", "Capital, partners, credit reporting"],
                ["CTO", "Month 1", "300,000", "App, rails, store builds, uptime"],
                ["Finance &amp; Compliance Officer", "Month 1–2", "280,000", "Books, PAYE, AML log, lender pack"],
                ["Growth Lead", "Month 2", "320,000", "CAC, ASO, radio, WhatsApp"],
                ["Customer Success", "Month 3", "220,000", "WhatsApp SLA, disputes, KYC help"],
                ["Ops / Agent Manager", "Month 3–4", "250,000", "Agents, float ops, incidents"],
                ["Field agents ×6", "Month 4–6", "120,000 each + commission", "Lilongwe, Blantyre, Mzuzu onboarding"],
            ],
            [42 * mm, 28 * mm, 42 * mm, CONTENT_W - 112 * mm],
        ),
        P(
            "Loaded cost includes employer contributions at a planning rate. Actual contracts will follow Malawi "
            "labour law (written particulars, NSS, PAYE). Agents may be employed or contracted with a retainer plus "
            "per-meter commission, capped so CAC stays inside the marketing plan.",
        ),
        P("Hiring sequence versus cash", "h2"),
        P(
            "Payroll in the cash-flow model steps from MWK 0.90m / month (founder plus early finance and CTO) to MWK 4.0m "
            "only after month 20. That is the covenant we impose on ourselves: no office theatre. Performance review "
            "at month 6 decides whether the next city agents are hired or delayed.",
        ),
        figure(IMAGES / "fig-opex.png", "Figure 4 — Payroll versus marketing versus debt service at month 12 and 24.", CONTENT_W),
        P("Policies the Finance hire will file", "h2"),
        bullets([
            "Employee handbook (conduct, data, customer funds, conflicts).",
            "Device and PIN policy — no shared admin accounts.",
            "Incident roster: CTO on-call for rails; CS on-call for WhatsApp 07:00–21:00.",
            "Equal treatment in hiring; Chichewa and English both acceptable for CS.",
        ]),
    ]
    make_doc(ROOT / "02-Go-To-Market" / "04-SmartPay-People-and-Organisation.pdf",
             "SmartPay — People and Organisation", "People  ·  Document 04", meta, story)


def build_stores(m):
    meta = {
        "kicker": "Mobile availability  ·  August 2026",
        "title": "Apple, Google &\nstore payments",
        "subtitle": "App Store + Play listings, Apple Pay, Google Pay,\nand a clean split from utility GMV.",
        "doc_id": "Document 05  ·  Go-to-market",
    }
    story = start()
    story += [
        P("05  ·  APPLE AND GOOGLE", "kicker"),
        P("Why this is in the loan", "h1"),
        AccentBar(),
        P(
            "A utility app that cannot be found on the App Store or Google Play is invisible to the customers who "
            "already live on those stores — including iPhone households and diaspora relatives who pay bills for "
            "family in Malawi. Developer programme fees are small in USD and material in process time. This document "
            "budgets both money and sequence so “available on iOS and Android” is a funded milestone, not a hope.",
        ),
        figure(IMAGES / "fig-apple-google.png",
               "Figure 7 — Store presence, wallet buttons, and PayChangu for real-world bills.", CONTENT_W),
        P("Accounts and listings", "h2"),
        branded_table(
            ["Item", "Provider", "Cash cost (plan)", "Notes"],
            [
                ["Apple Developer Program", "Apple", "USD 99 / year ≈ MWK 0.17–0.20m", "D-U-N-S, legal entity = company"],
                ["Google Play Console", "Google", "USD 25 once ≈ MWK 45,000", "Identity verification"],
                ["Signing / notary / DUNS", "Local", "MWK 350,000", "Board resolution, apostille if asked"],
                ["Review screenshots / video", "Design", "MWK 800,000", "6.7\" iPhone + Play feature graphic"],
                ["Legal pages already live", "utilities.mw", "Hosted", "Privacy, terms, account deletion"],
                ["Pen-test / questionnaire", "Vendor", "MWK 1,200,000", "Finance-app review questions"],
                ["Contingency / rejected builds", "Internal", "MWK 400,000", "Resubmit cycles"],
            ],
            [42 * mm, 28 * mm, 48 * mm, CONTENT_W - 118 * mm],
        ),
        P("Apple Pay and Google Pay", "h2"),
        P(
            "<b>Apple Pay</b> (PassKit / PayChangu hosted checkout where Apple Pay is offered) and <b>Google Pay</b> "
            "give carded users a one-touch pay sheet. They sit beside Airtel Money, TNM Mpamba, and bank transfer. "
            "They are not a replacement for mobile money. They are how SmartPay looks complete to iOS users and to "
            "anyone whose card already lives in a big-tech wallet.",
        ),
        P(
            "<b>Policy split (critical for credit and for Apple review):</b> buying an ESCOM token or paying a water "
            "board is a real-world utility service. That volume is processed by PayChangu, not as an in-app digital "
            "good. Apple’s and Google’s 15–30% digital-goods fees therefore do <i>not</i> apply to GMV. If we later "
            "sell a purely digital extra (for example, an in-app premium insights pack with no real-world analogue), "
            "that SKU will use In-App Purchase / Play Billing. The loan model assumes GMV stays outside IAP.",
        ),
        P("Store review realities for a payments app", "h2"),
        bullets([
            "Bundle ID com.smartpay.myutilities; demo account for App Review; HTTPS only.",
            "Data-safety / nutrition labels: name, phone, email, financial info, identifiers — as in internal STORE_SUBMISSION guide.",
            "Account deletion URL live: utilities.mw/account/delete.",
            "Encryption questionnaire: standard HTTPS, no custom military crypto.",
            "PayChangu opens in browser / SFSafariView and returns via myutilities:// deep link.",
            "Not a kids app; not a gambling app; not a crypto exchange.",
        ]),
        P("Budget sleeve: MWK 5.0 million", "h2"),
        branded_table(
            ["Workstream", "MWK"],
            [
                ["Developer programmes, legal, DUNS, identity", "700,000"],
                ["Listing design, screenshots, feature graphic, ASO copy EN/NY", "1,100,000"],
                ["Apple Pay / Google Pay engineering &amp; QA on PayChangu checkout", "1,800,000"],
                ["Security questionnaire, privacy review, resubmission buffer", "1,400,000"],
                ["Total sleeve", "5,000,000"],
            ],
            [CONTENT_W - 40 * mm, 40 * mm],
        ),
        P("Milestone the second loan tranche hangs on", "h2"),
        P(
            "Tranche B (30%) is proposed against evidence that both store listings have been submitted (or Play "
            "internal testing plus App Store “Waiting for Review”). That aligns the lender’s money with public "
            "availability — the core of this application.",
        ),
    ]
    make_doc(ROOT / "02-Go-To-Market" / "05-SmartPay-Apple-Google-Payments.pdf",
             "SmartPay — Apple and Google Payments", "Apple & Google  ·  Document 05", meta, story)


def build_cashflow(m):
    rows = m["rows"]
    meta = {
        "kicker": "Financial records  ·  August 2026",
        "title": "Cash-flow\nprojections",
        "subtitle": "48 months  ·  base case  ·  MWK\nTied to the MWK 95 million facility.",
        "doc_id": "Document 06  ·  Financials",
    }
    story = start()
    story += [
        P("06  ·  CASH-FLOW PROJECTIONS", "kicker"),
        P("Assumptions (base case)", "h1"),
        AccentBar(),
        bullets([
            f"Loan inflow month 1: {money(m['loan'])}. Owner capital recognised month 1: {money(m['owner'])}.",
            "Average ticket MWK 8,200. Net take 3.0% of GMV after payment-rail costs.",
            "Corporate subscriptions from month 2, ramping toward 80 accounts at MWK 22,000.",
            "Transactions: 800 in month 1, +22% monthly through month 10, then +10% through month 24, then +5%.",
            f"Interest 18% p.a. reducing (indicative). Grace 6 months at {money(m['io'])}. Then {money(m['pay'])} for 42 months.",
            "Payroll, marketing, rent, cloud as in the people and marketing documents. No extra equity rounds in the model.",
        ]),
        Callout(
            "How to read this",
            "These are management projections for credit discussion, not audited statements and not a promised rate. "
            "The lender will overlay its own pricing. Closing cash is modelled after debt service and stays positive "
            "in this base case.",
            CONTENT_W,
        ),
        Spacer(1, 6),
        figure(IMAGES / "fig-gmv-revenue.png", "Figure 1 — GMV and net revenue, 48 months.", CONTENT_W),
        figure(IMAGES / "fig-cash.png", "Figure 3 — Closing cash after debt service.", CONTENT_W),
        P("Year 1 — monthly (MWK thousands)", "h2"),
    ]
    y1 = []
    for r in rows[:12]:
        y1.append([
            str(r["m"]),
            f"{r['txns']:,}",
            f"{r['gmv']/1000:,.0f}",
            f"{r['rev']/1000:,.0f}",
            f"{r['opex']/1000:,.0f}",
            f"{r['debt']/1000:,.0f}",
            f"{r['netcf']/1000:,.0f}",
            f"{r['close']/1000:,.0f}",
        ])
    story.append(branded_table(
        ["Mo", "Txns", "GMV", "Rev", "Opex", "Debt", "Net CF", "Close"],
        y1,
        [16*mm, 22*mm, 24*mm, 22*mm, 22*mm, 22*mm, 24*mm, CONTENT_W - 152*mm],
    ))
    story.append(P("Figures in MWK thousands except transaction count. Month 1 net CF includes loan and capital inflows.", "caption"))
    story.append(P("Years 2–4 — quarterly close (MWK million)", "h2"))
    qrows = []
    for mth in range(15, 49, 3):
        r = rows[mth - 1]
        qrows.append([
            f"M{mth}",
            f"{r['txns']:,}",
            f"{r['gmv']/1e6:.1f}",
            f"{r['rev']/1e6:.2f}",
            f"{r['opex']/1e6:.2f}",
            f"{r['debt']/1e6:.2f}",
            f"{r['close']/1e6:.1f}",
        ])
    story.append(branded_table(
        ["Quarter end", "Txns / mo", "GMV", "Revenue", "Opex", "Debt", "Cash"],
        qrows,
        [28*mm, 28*mm, 24*mm, 26*mm, 24*mm, 24*mm, CONTENT_W - 154*mm],
    ))
    r12, r24, r48 = rows[11], rows[23], rows[47]
    story += [
        P("Totals the credit file should remember", "h2"),
        branded_table(
            ["Point", "Revenue", "Closing cash"],
            [
                ["End month 12", mill(r12["rev"]) + " / month", mill(r12["close"])],
                ["End month 24", mill(r24["rev"]) + " / month", mill(r24["close"])],
                ["End month 48", mill(r48["rev"]) + " / month", mill(r48["close"])],
            ],
            [40 * mm, 60 * mm, CONTENT_W - 100 * mm],
        ),
        figure(IMAGES / "fig-opex.png", "Figure 4 — Cost mix at month 12 versus 24.", CONTENT_W),
        P(
            "Sensitivity (management): a 20% slower transaction ramp delays cash-flow inflection by roughly a "
            "quarter but, with the six-month grace and MWK 25 million float sleeve, does not exhaust opening cash "
            "in the first year. A 3-point higher interest rate (21% vs 18%) is absorbable in the month-24 cash "
            "position; we would slow hiring before missing an instalment.",
            "body",
        ),
    ]
    make_doc(ROOT / "03-Financials" / "06-SmartPay-Cash-Flow-Projections.pdf",
             "SmartPay — Cash-Flow Projections", "Cash flow  ·  Document 06", meta, story)


def build_use_of_funds(m):
    meta = {
        "kicker": "Financials  ·  August 2026",
        "title": "Use of funds\n& drawdown",
        "subtitle": "Every kwacha of the MWK 95 million\nmapped to an outcome in the plan.",
        "doc_id": "Document 07  ·  Financials",
    }
    story = start()
    story += [
        P("07  ·  USE OF FUNDS", "kicker"),
        P("Proceeds map", "h1"),
        AccentBar(),
        figure(IMAGES / "fig-use-of-funds.png", "Figure 2 — Six sleeves, one facility.", CONTENT_W),
        branded_table(
            ["Sleeve", "MWK", "%", "Control"],
            [
                ["Team and payroll", "24,000,000", "25.3%", "Finance hire; payroll account"],
                ["Marketing and acquisition", "22,000,000", "23.2%", "Growth Lead; monthly CAC report"],
                ["Payment float / WC", "25,000,000", "26.3%", "Ops; daily PayChangu balance"],
                ["Apple / Google / wallets", "5,000,000", "5.3%", "CTO; store dashboard evidence"],
                ["Cloud, compliance, insurance", "12,000,000", "12.6%", "Finance; policy copies"],
                ["Contingency", "7,000,000", "7.4%", "Director + lender no-objection over 1.5m"],
                ["Total", "95,000,000", "100%", "Tranche A 70% / B 30%"],
            ],
            [48 * mm, 32 * mm, 22 * mm, CONTENT_W - 102 * mm],
        ),
        P(
            "Tranche A (MWK 66,500,000) funds float, first payroll, developer accounts, and the Lilongwe marketing "
            "burst. Tranche B (MWK 28,500,000) funds the remainder of acquisition and Blantyre / Mzuzu stand-up after store "
            "submission evidence. Unused contingency returns toward prepayment, not toward unplanned headcount.",
        ),
    ]
    make_doc(ROOT / "03-Financials" / "07-SmartPay-Use-of-Funds.pdf",
             "SmartPay — Use of Funds", "Use of funds  ·  Document 07", meta, story)


def build_cover_letter(m):
    meta = {
        "kicker": "Supporting pack  ·  August 2026",
        "title": "Cover letter\nto the lender",
        "subtitle": "One page of intent, then the file.",
        "doc_id": "Document 08  ·  Supporting",
    }
    story = start()
    story += [
        P("08  ·  COVER LETTER", "kicker"),
        P("SMARTPAY UTILITIES LIMITED", "h1"),
        AccentBar(),
        P("Lilongwe  ·  20 August 2026", "small"),
        P("The Credit Manager,<br/>SME / Business Banking / Development Finance", "body"),
        P("Dear Sir / Madam,", "body"),
        P(
            "Please find enclosed a confidential credit pack for SmartPay Utilities Limited (COY-Q4AFLVD). We request "
            f"a {money(m['loan'])} term facility to take a live Malawi utility-payments product onto the Apple App "
            "Store and Google Play, to switch on Apple Pay and Google Pay beside mobile money, and to fund the first "
            "employed team, marketing, and fulfilment float.",
        ),
        P(
            "I am the subscriber and director. Paid-up capital is MWK 5,000,000. The software and brand are already "
            "built. This application is about distribution and operating cash, not about whether the product exists.",
        ),
        P(
            "The business plan (Document 01) is the spine. The loan application (Document 02) is the ask. Everything "
            "in folder 04 is the supporting file a credit analyst usually still needs. I am available in Lilongwe for "
            "a site visit and a product walkthrough on a production device.",
        ),
        P("Yours faithfully,", "body"),
        Spacer(1, 16),
        P("<b>Bilal Luwemba</b><br/>Director &amp; CEO<br/>+265 984 664 723  ·   bilallevyluwemba@gmail.com"),
    ]
    make_doc(ROOT / "04-Lender-Supporting-Pack" / "08-Cover-Letter.pdf",
             "SmartPay — Cover Letter", "Cover letter  ·  Document 08", meta, story)


def build_exec(m):
    r12, r24 = m["rows"][11], m["rows"][23]
    meta = {
        "kicker": "Supporting pack  ·  August 2026",
        "title": "Executive\nsummary",
        "subtitle": "Three-minute read for a credit committee.",
        "doc_id": "Document 09  ·  Supporting",
    }
    story = start()
    story += [
        P("09  ·  EXECUTIVE SUMMARY", "kicker"),
        P("Situation", "h1"),
        AccentBar(),
        P(
            "Utility bills in Malawi are still operationally hard. SmartPay is incorporated, capitalised at "
            "MWK 5 million, and has shipped a Flutter + PayChangu product (utilities.mw). The gap is public-store "
            "distribution, modern wallets, people, and float.",
        ),
        P("Complication", "h2"),
        P(
            "Without App Store / Play presence the company cannot reach iPhone and high-intent Android users. Without "
            "float, prepaid tokens fail. Without a Finance hire, a lender cannot get a clean monthly pack. All three "
            "are capital problems, not idea problems.",
        ),
        P("Ask", "h2"),
        P(
            f"MWK 95 million, 48 months, six-month grace. Modelled (indicative 18% reducing) interest-only "
            f"{money(m['io'])}, then {money(m['pay'])}. Drawdown 70/30 with the second tranche on store-listing evidence.",
        ),
        P("Answer / outcome", "h2"),
        P(
            f"Base case: month-12 revenue {mill(r12['rev'])} / month and cash {mill(r12['close'])}; month-24 revenue "
            f"{mill(r24['rev'])} and cash {mill(r24['close'])}. Aim: 20,000 Year-1 active payers; 100,000 within 36 "
            "months; bills paid in seconds; Apple and Google as permanent shelves. Risks are rails, take-rate, and "
            "key-person — mitigated in Document 12.",
        ),
    ]
    make_doc(ROOT / "04-Lender-Supporting-Pack" / "09-Executive-Summary.pdf",
             "SmartPay — Executive Summary", "Executive summary  ·  Document 09", meta, story)


def build_checklist():
    meta = {
        "kicker": "Supporting pack  ·  August 2026",
        "title": "Document\nchecklist",
        "subtitle": "What else a Malawian credit file usually still needs.",
        "doc_id": "Document 10  ·  Supporting",
    }
    story = start()
    rows = [
        ["A", "This pack: plan, application, marketing, people, Apple/Google, cash-flow, use of funds", "Enclosed"],
        ["B", "Certificate of incorporation / COY-Q4AFLVD extracts", "Provide certified copy"],
        ["C", "Memorandum &amp; articles (already executed)", "Certified copy from director files"],
        ["D", "Director national ID / passport + proof of Lilongwe address", "KYC originals"],
        ["E", "Tax registration (TPIN) and any MRA correspondence", "If issued; else application proof"],
        ["F", "Business bank statements (6–12 months) once account is seasoned", "Open / continue in company name"],
        ["G", "Personal bank statements of director (3–6 months)", "KYC"],
        ["H", "Proof of paid-up capital / source of MWK 5,000,000", "Accountant letter + traces"],
        ["I", "PayChangu merchant confirmation / contract", "From payments file"],
        ["J", "utilities.mw privacy, terms, deletion URLs (printouts)", "Live — attach screenshots"],
        ["K", "App screenshots / TestFlight or internal-testing access", "CTO"],
        ["L", "Lease or licence for operating address", "When signed"],
        ["M", "Insurance quotes (cyber, D&amp;O, office)", "Finance hire, month 1"],
        ["N", "Board / director resolution to borrow", "To be passed on lender’s form"],
        ["O", "Personal guarantee form (if required)", "Lender precedent"],
        ["P", "Collateral schedule / asset list", "Document 14"],
        ["Q", "CV of director (Bilal Luwemba) and CTO CV when appointed", "Document 15 + hire file"],
        ["R", "Credit reference / CBM reports as lender instructs", "Consent enclosed on request"],
        ["S", "Environmental / social: office-only digital services, no factory", "N/A — note in file"],
        ["T", "Beneficial ownership declaration (single subscriber)", "Director to sign"],
    ]
    story += [
        P("10  ·  WHAT ELSE IS NEEDED", "kicker"),
        P("Analyst checklist", "h1"),
        AccentBar(),
        P(
            "Folder 04 exists because a business plan never travels alone. Items marked “enclosed” are in this pack. "
            "Items marked as actions are the director’s follow-up before or at offer-letter stage.",
        ),
        branded_table(["#", "Item", "Status"], rows, [12 * mm, CONTENT_W - 52 * mm, 40 * mm]),
    ]
    make_doc(ROOT / "04-Lender-Supporting-Pack" / "10-Document-Checklist.pdf",
             "SmartPay — Document Checklist", "Checklist  ·  Document 10", meta, story)


def build_kyc():
    meta = {
        "kicker": "Supporting pack  ·  August 2026",
        "title": "KYC &\ncompliance",
        "subtitle": "How we handle identity, money, and data.",
        "doc_id": "Document 11  ·  Supporting",
    }
    story = start()
    story += [
        P("11  ·  KYC AND COMPLIANCE", "kicker"),
        P("Company KYC", "h1"),
        AccentBar(),
        bullets([
            "Single natural-person beneficial owner: Bilal Luwemba.",
            "No bearer shares. Private company, max 50 members, no public invitation (memorandum).",
            "Customer KYC-lite at app layer: phone/email OTP, PIN, optional biometrics; meter numbers saved.",
            "Payments KYC sits primarily with PayChangu as licensed rail; SmartPay does not hold a banking book.",
            "Privacy policy and deletion path already required for Apple/Google and already specified on utilities.mw.",
            "Finance hire owns a simple AML log: large organisation onboarding, chargebacks, unusual velocity.",
            "We will take legal advice before any activity that would require a separate RBM payments licence.",
        ]),
        P(
            "This section is operational, not a legal opinion. The lender’s compliance team should overlay Bank of "
            "Malawi and Financial Intelligence Authority expectations as they apply to the facility and to our partners.",
            "small",
        ),
    ]
    make_doc(ROOT / "04-Lender-Supporting-Pack" / "11-KYC-and-Compliance.pdf",
             "SmartPay — KYC and Compliance", "KYC  ·  Document 11", meta, story)


def build_risk():
    meta = {
        "kicker": "Supporting pack  ·  August 2026",
        "title": "Risk\nregister",
        "subtitle": "What can go wrong, and who owns the control.",
        "doc_id": "Document 12  ·  Supporting",
    }
    story = start()
    story += [
        P("12  ·  RISK REGISTER", "kicker"),
        P("Top risks", "h1"),
        AccentBar(),
        branded_table(
            ["ID", "Risk", "L", "I", "Owner", "Control"],
            [
                ["R1", "Biller API / PayChangu outage", "M", "H", "CTO", "Status page, dual messaging, manual token SOP"],
                ["R2", "Float too thin at month-end", "M", "H", "Ops", "MWK 25m sleeve; daily balance; cap promotions"],
                ["R3", "Store rejection delays Tranche B", "M", "M", "CTO", "Follow STORE_SUBMISSION; demo account; buffer cash"],
                ["R4", "CAC above MWK 1,800", "M", "M", "Growth", "Kill radio; double down on referrals/agents"],
                ["R5", "Key-person (CEO/CTO)", "M", "H", "Board", "Runbooks; Finance hire; documented credentials vault"],
                ["R6", "Fraud / social engineering", "M", "H", "CS+CTO", "PIN, device list, velocity limits, WhatsApp verification"],
                ["R7", "FX on USD Apple fees", "L", "L", "Finance", "Annual amount is small; contingency sleeve"],
                ["R8", "Rate higher than 18% model", "M", "M", "CEO", "Re-run DSCR; slow hiring before missing instalment"],
                ["R9", "Regulatory perimeter", "L", "H", "CEO+counsel", "Stay on partner rails; legal memo if products expand"],
                ["R10", "Brand / support failure", "M", "M", "CS", "SLA 07:00–21:00; public receipts"],
            ],
            [14*mm, 48*mm, 12*mm, 12*mm, 22*mm, CONTENT_W - 108*mm],
        ),
        P("L = likelihood, I = impact (H/M/L). Reviewed monthly in the lender reporting pack.", "caption"),
    ]
    make_doc(ROOT / "04-Lender-Supporting-Pack" / "12-Risk-Register.pdf",
             "SmartPay — Risk Register", "Risk  ·  Document 12", meta, story)


def build_timeline():
    meta = {
        "kicker": "Supporting pack  ·  August 2026",
        "title": "Implementation\ntimeline",
        "subtitle": "Eighteen months the lender can inspect.",
        "doc_id": "Document 13  ·  Supporting",
    }
    story = start()
    story += [
        P("13  ·  IMPLEMENTATION TIMELINE", "kicker"),
        P("Inspectable milestones", "h1"),
        AccentBar(),
        figure(IMAGES / "fig-rollout-map.png", "Figure 10 — City sequence.", CONTENT_W),
        branded_table(
            ["When", "Milestone", "Evidence"],
            [
                ["Wk 1–2", "KYC file complete; Apple &amp; Play accounts opened", "Screenshots, invoices"],
                ["Wk 3–6", "CTO + Finance + Growth hired; Tranche A float loaded", "Contracts, PayChangu balance"],
                ["Mo 2–3", "Listings submitted; Apple Pay/Google Pay on checkout", "Store Connect / Play Console"],
                ["Mo 4", "Public download; Lilongwe radio+WhatsApp burst", "Store URLs, spend ledger"],
                ["Mo 6", "Grace-period interest current; ≥2,000 monthly txns path", "Bank + product analytics"],
                ["Mo 7", "First amortising instalment", "Bank debit"],
                ["Mo 8–10", "Blantyre agents live", "Agent contracts, meters saved"],
                ["Mo 12", "Base-case ~8,000 txns; independent books review", "Document 06 vs actuals"],
                ["Mo 18", "Mzuzu lightweight; organisation revenue visible", "MRR report"],
            ],
            [28 * mm, 70 * mm, CONTENT_W - 98 * mm],
        ),
    ]
    make_doc(ROOT / "04-Lender-Supporting-Pack" / "13-Implementation-Timeline.pdf",
             "SmartPay — Implementation Timeline", "Timeline  ·  Document 13", meta, story)


def build_security():
    meta = {
        "kicker": "Supporting pack  ·  August 2026",
        "title": "Security &\ncollateral",
        "subtitle": "What we can offer, subject to valuation.",
        "doc_id": "Document 14  ·  Supporting",
    }
    story = start()
    story += [
        P("14  ·  SECURITY AND COLLATERAL", "kicker"),
        P("Proposed security package", "h1"),
        AccentBar(),
        P(
            "Final security is the lender’s decision. We propose a package that matches a software-led SME rather "
            "than a property developer.",
        ),
        branded_table(
            ["Instrument", "Description", "Comment"],
            [
                ["All-asset debenture", "Company receivables, equipment, bank accounts", "Primary"],
                ["Assignment of receivables", "PayChangu collections after fulfilment costs", "Notice to partner if required"],
                ["IP charge", "SmartPay software, trademarks to be filed", "Register once TM filed"],
                ["Director guarantee", "Bilal Luwemba, limited or unlimited as negotiated", "Legal advice on both sides"],
                ["Account charge", "Operating account + float account", "Sweep covenants"],
                ["Insurance assignment", "Cyber / D&amp;O once placed", "Loss-payee clause"],
            ],
            [40 * mm, 70 * mm, CONTENT_W - 110 * mm],
        ),
        P(
            "There is no titled commercial building in this application. Cash flow and the going-concern software "
            "business are the repayment source. Collateral is credit enhancement, not the business model.",
            "body",
        ),
    ]
    make_doc(ROOT / "04-Lender-Supporting-Pack" / "14-Security-and-Collateral.pdf",
             "SmartPay — Security and Collateral", "Security  ·  Document 14", meta, story)


def build_founder():
    meta = {
        "kicker": "Supporting pack  ·  August 2026",
        "title": "Founder &\nmanagement",
        "subtitle": "Who is asking, and who is building.",
        "doc_id": "Document 15  ·  Supporting",
    }
    story = start()
    story += [
        P("15  ·  FOUNDER PROFILE", "kicker"),
        P("Bilal Luwemba — Director & CEO", "h1"),
        AccentBar(),
        P(
            "Lilongwe.  bilallevyluwemba@gmail.com  ·  +265 984 664 723. Founder of SmartPay Utilities. Education: "
            "Business Management and Information Systems, Malawi College of Accountancy (programming, accounting, "
            "business systems). Experience: accounts at Sana Mega (2024–2025) — bookkeeping, reconciliations, "
            "invoices; Naeem Investment (2019–2021) — records and stakeholder communication. Languages: English "
            "(professional), Chichewa (native). Full CV is available as a separate PDF on the director’s file.",
        ),
        P("Chief Technology Officer — to be hired", "h2"),
        P(
            "Architecture, Flutter/web delivery, PayChangu integration, and store builds are a Month-1 hire funded "
            "from the payroll sleeve. The shipped app, deep links, wallet, and organisation features are company "
            "assets. A certified CV for the appointed CTO will be added to the credit file when the offer is accepted.",
        ),
        P("Governance", "h2"),
        P(
            "Until a broader board is appointed, the subscriber-director is the governing mind. The Finance hire "
            "creates a second pair of eyes on cash. Lender reporting is monthly whether or not a covenant pack is "
            "yet in the offer letter — because that is how we intend to run the company.",
        ),
    ]
    make_doc(ROOT / "04-Lender-Supporting-Pack" / "15-Founder-and-Management.pdf",
             "SmartPay — Founder and Management", "Founder  ·  Document 15", meta, story)


def build_index(m):
    meta = {
        "kicker": "Pack index  ·  August 2026",
        "title": "SmartPay loan pack\ncontents",
        "subtitle": "How to read this folder.",
        "doc_id": "Document 00  ·  Index",
    }
    story = start()
    story += [
        P("00  ·  INDEX", "kicker"),
        P("How this pack is organised", "h1"),
        AccentBar(),
        P(
            "All documents share the 2026 SmartPay identity (lightning-bolt mark, mint #99E1D9, deep teal, Plus "
            "Jakarta Sans) and the same header/footer. Logos sit in the <b>logos</b> folder. Photographs and labelled "
            "figures sit in <b>images</b>.",
        ),
        branded_table(
            ["Folder", "File", "Why it exists"],
            [
                ["01-Core", "01 Business Plan", "Spine: market, product, people, stores, numbers, ask"],
                ["01-Core", "02 Loan Application", "Formal request and declaration"],
                ["02-Go-To-Market", "03 Marketing Plan", "How MWK 22m acquires payers"],
                ["02-Go-To-Market", "04 People", "Twelve seats and payroll logic"],
                ["02-Go-To-Market", "05 Apple &amp; Google", "Store availability and wallet payments"],
                ["03-Financials", "06 Cash-flow", "48-month base case"],
                ["03-Financials", "07 Use of funds", "MWK 95m sleeves and tranches"],
                ["04-Lender-Supporting-Pack", "08–15", "Cover letter, summary, KYC, risk, timeline, security, CVs"],
                ["logos / images", "Brand + figures", "For reprinting letterhead and slides"],
            ],
            [42 * mm, 48 * mm, CONTENT_W - 90 * mm],
        ),
        kpi_row(
            [
                ("Ask", "MWK 95 million"),
                ("Term", "48 months"),
                ("Grace", "6 months"),
                ("Capital already in", "MWK 5 million"),
            ],
            CONTENT_W,
        ),
    ]
    make_doc(ROOT / "00-Pack-Index.pdf",
             "SmartPay — Pack Index", "Index  ·  Document 00", meta, story)


def main():
    m = model()
    build_index(m)
    build_business_plan(m)
    build_loan_app(m)
    build_marketing(m)
    build_people(m)
    build_stores(m)
    build_cashflow(m)
    build_use_of_funds(m)
    build_cover_letter(m)
    build_exec(m)
    build_checklist()
    build_kyc()
    build_risk()
    build_timeline()
    build_security()
    build_founder()
    print("PDFs written under", ROOT)


if __name__ == "__main__":
    main()
