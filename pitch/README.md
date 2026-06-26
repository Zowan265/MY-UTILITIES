# SmartPay Utilities — Pitch & Investor Materials

Complete go-to-market plan, investor pitch deck, and supporting documents for selling SmartPay Utilities as a new market service.

## Quick Start

1. **Open the pitch deck** (requires Microsoft PowerPoint 2016+ or Office 365 for Morph transitions):
   ```
   pitch/SmartPay_Utilities_Pitch_Deck.pptx
   ```

2. **Print or email the one-pager PDF:**
   ```
   pitch/SmartPay_Investor_One_Pager.pdf
   ```

3. **Regenerate everything** after edits to `team_config.py`:
   ```bash
   python3 pitch/generate_pitch_deck.py
   python3 pitch/generate_one_pager_pdf.py
   ```

4. **Customize** funding ask, team bios, and user/GMV in `pitch/team_config.py`.

---

## Files

| File | Purpose |
|------|---------|
| `SmartPay_Utilities_Pitch_Deck.pptx` | 17-slide investor deck with Morph transitions |
| `SmartPay_Investor_One_Pager.pdf` | Printable single-page investor summary |
| `team_config.py` | **Edit here:** team, funding ask, traction numbers |
| `generate_pitch_deck.py` | Regenerate PowerPoint |
| `generate_one_pager_pdf.py` | Regenerate PDF one-pager |
| `PITCH_PLAN.md` | Full go-to-market & pitch strategy |
| `EXECUTIVE_SUMMARY.md` | 1-page company overview for email |
| `INVESTOR_ONE_PAGER.md` | Markdown version of one-pager |
| `COMPETITIVE_ANALYSIS.md` | Why SmartPay beats USSD, banks, agents |
| `INVESTOR_FAQ.md` | Anticipated investor Q&A |
| `FINANCIAL_MODEL_TEMPLATE.md` | Spreadsheet model inputs & projections |
| `ELEVATOR_PITCH.md` | 30s / 60s / 2min pitch scripts |
| `DEMO_SCRIPT.md` | Live product demo walkthrough |
| `WHY_SMARTPAY_FOR_USERS.md` | Customer-facing value proposition |

---

## Pitch Deck Slides (17)

1. Title — SmartPay Utilities
2. The Problem
3. Our Solution
4. Market Opportunity
5. Product: Pay
6. Product: Wallet & Rewards
7. Product: Monitor & Automate
8. Product: Together (split bills, QR, corporate)
9. How It Works
10. Why SmartPay Wins (competitive matrix)
11. Business Model
12. Traction & Product (35 screens, 155+ tests, 28 APIs)
13. Go-to-Market
14. Financial Projections
15. **The Team** (Bilal Luwemba + advisors)
16. The Ask (MK 50M Seed)
17. Vision — The Utility Layer for Africa

---

## Before Your First Pitch

- [ ] Update `team_config.py` with advisor names and your bio details
- [ ] Set real user/GMV in `team_config.py` once you have live data
- [ ] Adjust funding amount if needed
- [ ] Copy `FINANCIAL_MODEL_TEMPLATE.md` into Excel/Sheets
- [ ] Practice demo with `DEMO_SCRIPT.md`
- [ ] Print `SmartPay_Investor_One_Pager.pdf`

---

## Morph Transitions

The deck uses PowerPoint **Morph** transitions between slides. Matching shape names (e.g. `morph_logo`, `morph_title`) animate smoothly when you advance slides.

**Requirements:** Microsoft PowerPoint 2016+, Office 365, or PowerPoint for Mac 2016+.  
Google Slides and Keynote do not support Morph — use PowerPoint for presentations.

---

*SmartPay Utilities Ltd. — Made in Malawi 🇲🇼*
