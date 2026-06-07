# Malawi Utility Features — Work Plan

**Scope:** 9 features (Utility Wallet and WhatsApp Integration removed per product decision).

## Feature Status

| # | Feature | Status | Backend | Web UI | Notes |
|---|---------|--------|---------|--------|-------|
| 1 | Multi-Utility Payments in One Place | ✅ Done | `transactions.py`, `providers.py` | `/buy` | ESCOM, water boards, TV |
| 2 | Smart Bill Reminders | 🔧 This sprint | `scheduling.py` | `/features` → Reminders tab | Due dates, low-balance alerts |
| 3 | Family Utility Management | 🔧 This sprint | `families.py` | `/features` → Family tab | Household roles, shared meters |
| 4 | Usage Analytics | ✅ Done | `insights.py`, `monitoring.py` | `/insights`, `/monitoring` | Trends, forecasts, budgets |
| 5 | AI Cost-Saving Suggestions | ✅ Done | `insights.py`, `automation.py` | `/smart`, `/insights` | Heuristic tips + predictions |
| 6 | Emergency Credit | 🔧 This sprint | `emergency_credit.py`, `emergency_credit_service.py` | `/features` → Emergency tab | PayChangu main balance disbursement; auto-repay on next purchase; 21-day term |
| 7 | Business Utility Dashboard | ✅ Done | `organizations.py` | `/organization` | Corporate meters, cheque billing |
| 8 | Community Reporting | 🔧 This sprint | `community.py` | `/features` → Community tab | Outages, faults, neighborhood alerts |
| 9 | Landlord & Tenant Features | 🔧 This sprint | `landlord.py` | `/features` → Landlord tab | Properties, units, tenant billing |

## Implementation Phases

### Phase 1 — Backend APIs (completed in this sprint)
- [x] `POST/GET /api/emergency-credit/*` — request, eligibility, repay
- [x] `POST/GET /api/community/*` — reports, upvotes, area feed
- [x] `POST/GET /api/landlord/*` — properties, units, tenant invites
- [x] `POST/GET /api/families/*` — household creation, members, shared meters
- [x] Wire routers in `server.py`

### Phase 2 — Web UI (completed in this sprint)
- [x] `MalawiFeaturesPage` at `/features` with 5 tabs
- [x] Landing page updated with 9-feature grid
- [x] Nav link in Layout sidebar

### Phase 3 — Flutter mobile (this sprint)
- [x] Emergency credit API methods in `api_service.dart`
- [x] `EmergencyCreditScreen` — request, history, outstanding balance
- [x] Buy flow checkout preview + confirm dialog with credit deduction
- [x] `PaymentScreen` breakdown (utility + credit + fee + total)
- [x] Home + Smart Assistant navigation to emergency credit
- [ ] Reminders, family, community, landlord tabs (web parity)

### Phase 4 — Enhancements (future)
- [ ] SMS/email delivery for bill reminders
- [x] PayChangu main balance disbursement for emergency credit
- [x] Auto-repay outstanding credit on next purchase (credit deducted first)
- [ ] ESCOM/LWB API for community report forwarding
- [ ] Landlord rent + utilities bundled invoicing

## MongoDB Collections

| Collection | Purpose |
|------------|---------|
| `emergency_credits` | Credit requests and repayments |
| `community_reports` | Outage/fault reports |
| `landlord_properties` | Properties with units and meters |
| `landlord_tenants` | Tenant assignments and invites |
| `families` | Household entities |
| `family_members` | Embedded in families doc |

## Testing Checklist

- [ ] Create bill reminder → appears in list
- [ ] Create family → add member → add shared meter
- [ ] Request emergency credit → eligibility check → status tracking
- [ ] Submit community report → visible in area feed → upvote
- [ ] Landlord creates property → adds unit → invites tenant
