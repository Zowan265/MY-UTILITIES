# SmartPay Utilities — Investor FAQ

## Company & Vision

**Q: What is SmartPay Utilities?**  
A: A Malawi-built mobile app and web platform for paying electricity (ESCOM), water, and TV subscriptions — with wallet, rewards, monitoring, automation, and group payment features.

**Q: What problem are you solving?**  
A: Utility payments in Malawi are fragmented, slow, and offer no visibility. Users queue at offices, struggle with USSD, lose token SMS messages, and can't track household spend. SmartPay makes it instant, recorded, and rewarding.

**Q: Why Malawi first?**  
A: Founders' market knowledge, live PayChangu integration, ESCOM prepaid dominance, and underserved digital utility layer. Malawi is the proof point for regional expansion.

**Q: What's the long-term vision?**  
A: Become the utility payment layer for East/Southern Africa — one app for every bill, every meter, every household and business.

---

## Product & Technology

**Q: Is the product live?**  
A: Yes. Production at utilities.mw with Flutter iOS/Android apps and FastAPI backend. PayChangu integration is live (demo mode available for testing).

**Q: What utilities are supported?**  
A: ESCOM electricity, LWB/BWB/NRW water, DStv/GOtv/StarTimes TV subscriptions.

**Q: How fast is token delivery?**  
A: Target P95 under 30 seconds from payment confirmation to token display.

**Q: What happens if the user is offline?**  
A: Offline transaction recovery queues payments and syncs when connectivity returns.

**Q: What languages are supported?**  
A: English and Chichewa — critical for mass adoption in Malawi.

**Q: How do you handle security?**  
A: JWT auth, PIN login, optional 2FA, separate transaction PIN, daily limits, fraud alerts, device management, and audit logs.

**Q: What's your tech stack?**  
A: Flutter (mobile), FastAPI/Python (backend), React (web), PayChangu (payments), Supabase (auth/storage), MySQL/MongoDB.

---

## Business Model

**Q: How do you make money?**  
A: 4% platform fee on every transaction, shown transparently before confirmation.

**Q: Why would users pay 4%?**  
A: Convenience (24/7, no queues), rewards (2% back), reliability (PDF receipts, history), and features (monitoring, split bills) that free channels don't offer. Net effective cost is ~2% after rewards.

**Q: What are unit economics?**  
A: Illustrative: MK 15,000 avg txn → MK 600 revenue → ~MK 450 gross profit after payment rails (75% margin). Customize with actual PayChangu fees.

**Q: Is there wallet float revenue?**  
A: Not currently prioritized; float may generate ancillary revenue via treasury products in future (with proper licensing).

**Q: Future revenue streams?**  
A: Corporate SaaS, API for property managers, premium analytics, B2B partnerships (solar, insurance, telco bundles).

---

## Market & Competition

**Q: Who are your competitors?**  
A: Mobile money USSD, bank apps, PayChangu direct, physical agents. See `COMPETITIVE_ANALYSIS.md`.

**Q: Why won't Airtel/TNM just build this?**  
A: Telcos optimize for generic P2P; we optimize for utility-specific workflows (saved meters, monitoring, split bills, corporate bulk). We can partner with telcos for distribution.

**Q: What's your defensibility?**  
A: Habit (saved meters, wallet), data (usage predictions), network (groups, referrals), brand ("the utility app"), and localization.

**Q: TAM/SAM/SOM?**  
A: Illustrative — TAM MK 180B+ total utility spend, SAM MK 45B digitally addressable, SOM 5% = MK 2.25B/year at scale. Validate with NSO/ESCOM data.

---

## Traction & Metrics

**Q: What traction do you have?**  
A: [Customize] Live product, X users, Y GMV/month, Z transactions. Production deployment complete with 37+ passing backend tests.

**Q: What metrics matter most?**  
A: GMV, net revenue, MAU, transactions per user/month, D30 retention, CAC, LTV, token delivery time, failed txn rate.

**Q: What's your retention strategy?**  
A: Wallet float, saved meters, scheduled payments, rewards balance, referral loops, and group memberships create switching costs.

---

## Go-to-Market

**Q: How do you acquire users?**  
A: Referral program (+500 points), social ads, campus ambassadors, landlord partnerships, seasonal campaigns (DStv, ESCOM peak), radio/influencer.

**Q: What's CAC target?**  
A: Under MK 2,000 per paying user (customize based on campaigns).

**Q: B2B strategy?**  
A: Organization accounts for NGOs, schools, landlords — bulk meter management, cheque workflows, employee dashboards.

---

## Funding & Use of Funds

**Q: How much are you raising?**  
A: [Customize] MK ___M / USD ___K seed round.

**Q: Use of funds?**  
A: 40% user acquisition, 30% product/engineering, 15% operations, 10% partnerships, 5% legal/compliance.

**Q: What milestones does this round achieve?**  
A: 50,000 users, MK 100M+ monthly GMV, 3+ corporate accounts, break-even on variable costs, Series A readiness in 18 months.

**Q: What's the exit path?**  
A: Strategic acquisition by telco/bank/payment company, or Series A → regional expansion → profitability.

---

## Legal & Regulatory

**Q: Are you licensed?**  
A: [Customize] Operating through PayChangu as licensed payment service provider. Pursuing [relevant Malawi fintech/PSP regulations].

**Q: Data protection?**  
A: Privacy policy at privacy@smartpay.mw. GDPR-aligned practices; Malawi data protection compliance in progress.

**Q: What about ESCOM/regulator relationships?**  
A: [Customize] Active discussions / partnership pipeline with utility providers.

---

## Team

**Q: Who's on the team?**  
A: [Customize with founder bios, relevant fintech/utilities/Malawi experience]

**Q: Key hires planned?**  
A: Head of Growth, Customer Success lead, Backend engineer (WhatsApp bot), Compliance advisor.

---

## Risks

**Q: Biggest risks?**  
A: API downtime (mitigated by offline queue), regulatory changes (PSP partnership), telco competition (depth + brand), low smartphone penetration (WhatsApp bot).

**Q: What if PayChangu changes terms?**  
A: Multi-rail strategy long-term; PayChangu is current primary with strong relationship.

---

*Prepare 2-sentence answers for each. Rehearse with `ELEVATOR_PITCH.md` and live demo.*
