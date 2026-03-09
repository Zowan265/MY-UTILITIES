# My Utilities - Fintech App PRD

## Original Problem Statement
A utilities fintech app and website for managing utility payments (waterboard, ESCOM/electricity, DStv) in Malawi. Features needed: save bought tokens, send tokens via SMS and email, OTP authentication for secure login, location tag for waterboard and ESCOM (GPS + predefined dropdown), PayChangu payment integration.

## User Personas
1. **Malawian Utility Customer** - Primary user who needs to purchase electricity (ESCOM), water, and TV subscription tokens digitally
2. **Family Member/Friend** - Recipients of shared tokens via SMS/Email
3. **Business Owner** - Managing multiple meter accounts and DStv decoders across locations

## Core Requirements (Static)
- OTP-based phone authentication
- Buy utility tokens (ESCOM electricity, Waterboard)
- Buy TV subscriptions (DStv, GOtv packages)
- Save/manage meter accounts and smart cards
- Share tokens via SMS and Email
- Location tagging (GPS auto-detect + manual dropdown) for utilities
- Transaction history
- Dark theme UI matching Flutter app aesthetic

## Architecture
- **Frontend**: React 19 + Tailwind CSS + Framer Motion
- **Backend**: FastAPI + MongoDB (Motor async driver)
- **Auth**: JWT tokens with OTP verification
- **Payments**: PayChangu integration (Demo mode)
- **SMS**: Twilio (Demo mode)
- **Email**: SendGrid (Demo mode)

## What's Been Implemented (March 2026)

### Authentication System
- [x] Phone-based OTP login flow
- [x] JWT token generation and validation
- [x] User profile management
- [x] Protected routes

### Dashboard
- [x] Bento grid layout with stats
- [x] Total spent display
- [x] Quick action cards (Electricity, Water, DStv, History)
- [x] Recent transactions widget

### Buy Token Flow
- [x] Provider selection grouped by type (Electricity, Water, TV Subscriptions)
- [x] Meter number input with saved accounts
- [x] Amount selection with quick buttons (for utilities)
- [x] GPS location auto-detection
- [x] Manual location dropdown
- [x] Confirmation modal
- [x] Payment processing (Demo mode)
- [x] Token generation (20-digit token)
- [x] Copy token functionality

### TV Subscriptions (NEW)
- [x] DStv packages (Premium, Compact Plus, Compact, Family, Access, Lite)
- [x] GOtv packages (Supa, Max, Plus, Value, Lite)
- [x] Smart Card / IUC Number input
- [x] Package-based pricing selection
- [x] Subscription renewal confirmation
- [x] Days display instead of Units for TV subscriptions

### Token Sharing
- [x] Share via SMS endpoint
- [x] Share via Email endpoint
- [x] Share modal with method selection

### Account Management
- [x] Save meter accounts and smart cards
- [x] List saved accounts with provider icons
- [x] Delete saved accounts
- [x] Location association (for utilities)

### Transaction History
- [x] List all transactions
- [x] Status badges (pending/success/failed)
- [x] Share from history
- [x] TV icon for DStv/GOtv transactions

### UI/UX
- [x] Dark theme (Zinc-950 base)
- [x] Electric Violet primary color
- [x] Inter + JetBrains Mono typography
- [x] Mobile-responsive design
- [x] Sidebar navigation (desktop)
- [x] Bottom navigation (mobile)
- [x] Page transitions with Framer Motion
- [x] Toast notifications
- [x] Provider categorization by type

## Providers Available
1. **ESCOM** - Electricity Supply Corporation of Malawi (5 locations)
2. **LWB** - Lilongwe Water Board (4 locations)
3. **BWB** - Blantyre Water Board (4 locations)
4. **NRWB** - Northern Region Water Board (3 locations)
5. **DSTV** - DStv MultiChoice Malawi (6 packages)
6. **GOTV** - GOtv MultiChoice Malawi (5 packages)

## Prioritized Backlog

### P0 - Critical
- [x] Real PayChangu payment integration (COMPLETED with live keys)
- [ ] Real Twilio SMS integration (requires API keys)
- [ ] Real SendGrid Email integration (requires API keys)

### P1 - High Priority
- [x] Subscription renewal reminders (COMPLETED)
- [x] Expiring subscriptions alerts on dashboard (COMPLETED)
- [ ] Transaction receipt download (PDF)
- [ ] Push notifications for payment status
- [ ] Transaction search and filtering
- [ ] Recurring payment schedules

### P2 - Medium Priority
- [ ] Multiple language support (Chichewa)
- [ ] Biometric authentication (WebAuthn)
- [ ] Spending analytics dashboard
- [ ] Bulk token purchases

### P3 - Nice to Have
- [ ] Dark/Light theme toggle
- [ ] Transaction export (CSV)
- [ ] Referral program
- [ ] In-app support chat

## Next Tasks
1. Set up Twilio for actual SMS OTP delivery
2. Configure SendGrid for email receipts
3. Add transaction receipt PDF generation
4. Implement push notifications
5. Add Airtime/Data bundles for Airtel/TNM

## Technical Notes
- PayChangu is LIVE with real API keys (pub-live-xxx, sec-live-xxx)
- Users are redirected to checkout.paychangu.com for payment
- Webhooks update transaction status after payment
- TV subscriptions have 30-day expiry tracking
- Renewal reminders can be configured per account
- Twilio and SendGrid are in Demo mode
- OTP codes are returned in API response for testing
