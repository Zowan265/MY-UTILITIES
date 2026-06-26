# SmartPay Utilities — Financial Model Template

> Copy this into Excel/Google Sheets. Replace `[INPUT]` cells with your assumptions.  
> All figures in **Malawian Kwacha (MK)** unless noted.

---

## Assumptions (Inputs)

| Variable | Year 1 | Year 2 | Year 3 | Notes |
|----------|--------|--------|--------|-------|
| Registered users (EOY) | [INPUT] | [INPUT] | [INPUT] | |
| Monthly active users (% of registered) | 40% | 50% | 55% | |
| Avg transactions/user/month | 2.5 | 3.5 | 4.0 | |
| Avg transaction value (MK) | 15,000 | 15,000 | 16,000 | |
| Platform fee rate | 4.0% | 4.0% | 3.5% | May reduce at scale |
| Payment rail cost (% of txn) | 1.0% | 0.9% | 0.8% | PayChangu estimate |
| Rewards cost (% of txn) | 1.0% | 1.0% | 1.0% | 2% points @ K0.5/pt |
| CAC (MK/user) | 2,000 | 1,500 | 1,200 | |
| Monthly churn | 8% | 6% | 5% | |

---

## Revenue Model (Monthly — Year 1 Example)

```
Monthly Active Users (MAU)     = Registered × MAU%
Total Transactions             = MAU × Txns/User
GMV                            = Transactions × Avg Txn Value
Platform Revenue (4%)          = GMV × 4%
Payment Rail Cost              = GMV × Rail Cost %
Rewards Cost                   = GMV × Rewards %
Net Revenue                    = Platform Revenue - Rail - Rewards
```

### Illustrative Year 1 Ramp

| Month | Users | MAU | Txns | GMV (MK) | Gross Rev (4%) | Net Rev |
|-------|-------|-----|------|----------|----------------|---------|
| M1 | 500 | 200 | 500 | 7.5M | 300K | 150K |
| M3 | 2,000 | 800 | 2,000 | 30M | 1.2M | 600K |
| M6 | 8,000 | 3,200 | 8,000 | 120M | 4.8M | 2.4M |
| M9 | 20,000 | 8,000 | 20,000 | 300M | 12M | 6M |
| M12 | 35,000 | 14,000 | 35,000 | 525M | 21M | 10.5M |

*Net rev assumes ~50% gross margin after rails + rewards.*

---

## Cost Structure (Monthly)

| Category | M1–M6 | M7–M12 | Notes |
|----------|-------|--------|-------|
| Engineering (2 FTE) | 800K | 1.2M | Salaries |
| Growth / marketing | 500K | 2M | Scales with CAC |
| Operations & support | 200K | 500K | |
| Infrastructure | 50K | 150K | Cloud, APIs |
| Legal & compliance | 100K | 100K | |
| Office / misc | 100K | 200K | |
| **Total OpEx** | **1.75M** | **4.15M** | |

---

## Unit Economics

| Metric | Formula | Target |
|--------|---------|--------|
| Revenue per txn | Avg txn × 4% | MK 600 |
| Variable cost per txn | Rail + rewards | MK 300 |
| Contribution margin | Rev - variable | MK 300 (50%) |
| LTV (12 mo) | Contribution × txns/mo × 12 | MK 9,000+ |
| CAC | Marketing / new users | MK 2,000 |
| LTV:CAC | LTV / CAC | > 3:1 |

---

## Funding Scenario

**Seed raise:** MK 50M (~USD 30K) — [customize]

| Use | Amount | % |
|-----|--------|---|
| User acquisition | 20M | 40% |
| Product engineering | 15M | 30% |
| Operations | 7.5M | 15% |
| Partnerships | 5M | 10% |
| Legal | 2.5M | 5% |

**Runway:** ~12–18 months depending on growth spend pace.

**Break-even trigger:** ~MK 8M net revenue/month (covers ~MK 4M OpEx at scale).

---

## 3-Year Summary (Illustrative)

| | Year 1 | Year 2 | Year 3 |
|---|--------|--------|--------|
| Registered users | 35,000 | 120,000 | 300,000 |
| Annual GMV | 2.5B | 12B | 35B |
| Platform revenue | 100M | 480M | 1.2B |
| Net revenue | 50M | 240M | 650M |
| OpEx | 35M | 80M | 150M |
| EBITDA | 15M | 160M | 500M |

*Illustrative only — stress-test with conservative and aggressive cases.*

---

## Sensitivity Analysis (Build in Spreadsheet)

1. **Fee compression:** What if fee drops to 3%? → Need 33% more volume
2. **CAC doubles:** Payback period extends from 2 mo → 4 mo
3. **Retention drops 5%:** LTV falls ~40%
4. **Avg txn rises 20%:** Revenue rises proportionally (ESCOM tariff increases help)

---

## Key Investor Metrics to Track

- Monthly GMV growth rate (target: 15–25% MoM early stage)
- Gross margin % (target: 50%+)
- LTV:CAC (target: 3:1+)
- D30 retention (target: 40%+)
- Revenue per employee
- Months of runway

---

*Pair with traction slides in the pitch deck. Investors will ask you to defend every `[INPUT]`.*
