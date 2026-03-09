# My Utilities - Fintech App PRD

## Original Problem Statement
A utilities fintech app and website for managing utility payments (waterboard, ESCOM/electricity) in Malawi. Features needed: save bought tokens, send tokens via SMS and email, OTP authentication for secure login, location tag for waterboard and ESCOM (GPS + predefined dropdown), PayChangu payment integration.

## User Personas
1. **Malawian Utility Customer** - Primary user who needs to purchase electricity (ESCOM) and water tokens digitally
2. **Family Member/Friend** - Recipients of shared tokens via SMS/Email
3. **Business Owner** - Managing multiple meter accounts across locations

## Core Requirements (Static)
- OTP-based phone authentication
- Buy utility tokens (ESCOM electricity, Waterboard)
- Save/manage meter accounts
- Share tokens via SMS and Email
- Location tagging (GPS auto-detect + manual dropdown)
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
- [x] Quick action cards (Electricity, Water, History, Accounts)
- [x] Recent transactions widget

### Buy Token Flow
- [x] Provider selection (ESCOM, LWB, BWB, NRWB)
- [x] Meter number input with saved accounts
- [x] Amount selection with quick buttons
- [x] GPS location auto-detection
- [x] Manual location dropdown
- [x] Confirmation modal
- [x] Payment processing (Demo mode)
- [x] Token generation (20-digit token)
- [x] Copy token functionality

### Token Sharing
- [x] Share via SMS endpoint
- [x] Share via Email endpoint
- [x] Share modal with method selection

### Account Management
- [x] Save meter accounts
- [x] List saved accounts
- [x] Delete saved accounts
- [x] Location association

### Transaction History
- [x] List all transactions
- [x] Status badges (pending/success/failed)
- [x] Share from history

### UI/UX
- [x] Dark theme (Zinc-950 base)
- [x] Electric Violet primary color
- [x] Inter + JetBrains Mono typography
- [x] Mobile-responsive design
- [x] Sidebar navigation (desktop)
- [x] Bottom navigation (mobile)
- [x] Page transitions with Framer Motion
- [x] Toast notifications

## Prioritized Backlog

### P0 - Critical
- [ ] Real PayChangu payment integration (requires API keys)
- [ ] Real Twilio SMS integration (requires API keys)
- [ ] Real SendGrid Email integration (requires API keys)

### P1 - High Priority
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
1. Integrate real payment gateway credentials
2. Set up Twilio for actual SMS OTP delivery
3. Configure SendGrid for email receipts
4. Add transaction receipt PDF generation
5. Implement push notifications

## Technical Notes
- PayChangu, Twilio, and SendGrid are in Demo mode
- OTP codes are returned in API response for testing
- Tokens are mock-generated (20-digit random numbers)
- Phone numbers auto-convert to +265 (Malawi) format
