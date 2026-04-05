# My Utilities - Fintech App PRD

## Original Problem Statement
A utilities fintech app and website for managing utility payments (waterboard, ESCOM/electricity, DStv/GOtv) in Malawi. Features needed: save bought tokens, secure app login with OTP (biometrics future), location tag for waterboard and ESCOM (GPS + predefined dropdown), PayChangu payment integration, Admin Dashboard with analytics, User Meter Monitoring Dashboard for tracking consumption.

## User Personas
1. **Malawian Utility Customer** - Primary user who needs to purchase electricity (ESCOM), water, and TV subscription tokens digitally
2. **Postpaid Utility User** - Users who want to track usage and compare with prepaid options
3. **Business Owner** - Managing multiple meter accounts and DStv decoders across locations
4. **Admin (Bilal Luwemba)** - Platform administrator monitoring users and transactions

## Core Requirements
- OTP-based phone authentication (biometrics planned for future)
- Buy utility tokens (ESCOM electricity, Waterboard)
- Buy TV subscriptions (DStv, GOtv packages)
- Save/manage meter accounts and smart cards
- Location tagging (GPS auto-detect + manual dropdown) for utilities
- Transaction history
- Dark theme UI
- Admin Dashboard with analytics
- User Meter Monitoring Dashboard

## Architecture
- **Frontend**: React 19 + Tailwind CSS + Framer Motion
- **Backend**: FastAPI + MongoDB (Motor async driver)
- **Auth**: JWT tokens with OTP verification
- **Payments**: PayChangu integration (LIVE API keys)
- **Database**: MongoDB (test_database)

## What's Been Implemented (April 2026)

### Authentication System ✅
- [x] Phone-based OTP login flow
- [x] JWT token generation and validation
- [x] User profile management
- [x] Protected routes
- [x] Admin role support

### Dashboard ✅
- [x] Bento grid layout with stats
- [x] Total spent display
- [x] Quick action cards (Electricity, Water, DStv, GOtv)
- [x] Recent transactions widget
- [x] Expiring subscriptions alerts

### Buy Token Flow ✅
- [x] Provider selection grouped by type
- [x] Meter number input with saved accounts
- [x] Amount selection with quick buttons
- [x] GPS location auto-detection
- [x] Manual location dropdown
- [x] Confirmation modal
- [x] PayChangu payment integration (LIVE)
- [x] Token generation (20-digit token)
- [x] Copy token functionality

### TV Subscriptions ✅
- [x] DStv packages (Premium, Compact Plus, Compact, Family, Access, Lite)
- [x] GOtv packages (Supa, Max, Plus, Value, Lite)
- [x] Smart Card / IUC Number input
- [x] Package-based pricing selection
- [x] 30-day subscription expiry tracking

### Admin Dashboard ✅ (NEW)
- [x] Analytics overview (Total Users, Revenue, Transactions, Success Rate)
- [x] Service breakdown by provider
- [x] Daily stats (last 7 days)
- [x] Users tab with admin badges
- [x] Transactions tab with status filters
- [x] Admin user seeding (Bilal Luwemba - 0984664723)
- [x] Role-based access control

### Meter Monitoring Dashboard ✅ (NEW)
- [x] List user's utility meters with stats
- [x] Meter selector for multiple meters
- [x] Summary cards (Total Spent, Units, Avg Purchase, Trend)
- [x] Monthly usage history with visual bars
- [x] Postpaid vs Prepaid comparison
- [x] Utility rate tiers display (ESCOM: Lifeline, Domestic, Standard, High Usage)
- [x] Energy saving tips
- [x] Recent transactions for selected meter

### Account Management ✅
- [x] Save meter accounts and smart cards
- [x] List saved accounts with provider icons
- [x] Delete saved accounts
- [x] Location association

### Deployment Files ✅ (NEW)
- [x] Dockerfile (multi-stage build)
- [x] docker-compose.yml
- [x] nginx.conf
- [x] supervisord.conf
- [x] railway.json
- [x] .env.example

## Providers Available
1. **ESCOM** - Electricity Supply Corporation of Malawi (5 locations)
2. **LWB** - Lilongwe Water Board (4 locations)
3. **BWB** - Blantyre Water Board (4 locations)
4. **NRWB** - Northern Region Water Board (3 locations)
5. **DSTV** - DStv MultiChoice Malawi (6 packages)
6. **GOTV** - GOtv MultiChoice Malawi (5 packages)

## API Endpoints

### Auth
- POST /api/auth/send-otp - Send OTP to phone
- POST /api/auth/verify-otp - Verify OTP and login
- GET /api/auth/me - Get current user
- PUT /api/auth/profile - Update profile

### Admin (requires admin role)
- GET /api/admin/analytics - Dashboard analytics
- GET /api/admin/users - List all users
- GET /api/admin/transactions - List all transactions
- PUT /api/admin/users/{user_id}/toggle-admin - Toggle admin status

### Meters (user-specific)
- GET /api/meters/list - List user's utility meters
- GET /api/meters/dashboard/{account_number} - Meter details
- GET /api/meters/rates/{provider_code} - Utility rate info

### Transactions
- POST /api/transactions - Create transaction
- GET /api/transactions - Get user's transactions
- GET /api/transactions/status/{tx_id} - Public status check

### Payments
- POST /api/payments/initiate - Start PayChangu payment
- POST /api/webhook/paychangu - Webhook handler
- GET/POST /api/payment/return - Return URL handler

## Prioritized Backlog

### P0 - Critical (DONE)
- [x] PayChangu payment integration (LIVE)
- [x] Admin Dashboard
- [x] Meter Monitoring Dashboard
- [x] Deployment files

### P1 - High Priority
- [ ] Transaction receipt download (PDF)
- [ ] Push notifications for payment status
- [ ] Transaction search and filtering

### P2 - Medium Priority
- [ ] Biometric authentication (WebAuthn)
- [ ] Multiple language support (Chichewa)
- [ ] Spending analytics charts
- [ ] Airtime/Data bundles (Airtel/TNM)

### P3 - Nice to Have
- [ ] Dark/Light theme toggle
- [ ] Transaction export (CSV)
- [ ] In-app support chat

## Technical Notes
- PayChangu uses LIVE API keys (pub-live-xxx, sec-live-xxx)
- Twilio and SendGrid removed per user request
- OTP codes returned in dev_otp field for testing
- Admin user seeded on startup: Bilal Luwemba (+265984664723)
- DB_NAME from .env (test_database)

## Test Credentials
- Admin: 0984664723 (Bilal Luwemba)
- Test User: 0991234567 (John Doe)
