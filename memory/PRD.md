# My Utilities - Fintech App PRD

## Original Problem Statement
A utilities fintech app and website for managing utility payments (waterboard, ESCOM/electricity, DStv/GOtv) in Malawi. Features: save bought tokens, secure app login with OTP, location tag for utilities, PayChangu payment integration, Admin Dashboard, Meter Monitoring Dashboard, TV Subscription Monitoring, PDF receipts, and push notifications.

## User Personas
1. **Malawian Utility Customer** - Primary user who needs to purchase electricity, water, and TV tokens
2. **Postpaid Utility User** - Users tracking usage and comparing with prepaid options
3. **TV Subscriber** - Users monitoring DStv/GOtv subscriptions and renewal schedules
4. **Admin (Bilal Luwemba)** - Platform administrator monitoring users and transactions

## Architecture
- **Frontend**: React 19 + Tailwind CSS + Framer Motion
- **Backend**: FastAPI + MongoDB (Motor async driver) + ReportLab (PDF)
- **Auth**: JWT tokens with OTP verification
- **Payments**: PayChangu integration (LIVE API keys)
- **Database**: MongoDB (test_database)

## What's Been Implemented (April 2026)

### Authentication System ✅
- [x] Phone-based OTP login flow
- [x] JWT token generation and validation
- [x] User profile management
- [x] Protected routes & Admin role support

### Dashboard ✅
- [x] Bento grid layout with stats
- [x] Quick action cards (Electricity, Water, DStv, GOtv)
- [x] Recent transactions widget
- [x] Expiring subscriptions alerts

### Buy Token Flow ✅
- [x] Provider selection (Electricity, Water, TV)
- [x] GPS location auto-detection
- [x] PayChangu payment integration (LIVE)
- [x] Token generation (20-digit)

### TV Subscriptions ✅
- [x] DStv packages (Premium, Compact Plus, Compact, Family, Access, Lite)
- [x] GOtv packages (Supa, Max, Plus, Value, Lite)
- [x] 30-day subscription expiry tracking

### Admin Dashboard ✅
- [x] Analytics overview (Users, Revenue, Transactions, Success Rate)
- [x] Service breakdown by provider
- [x] Daily stats (last 7 days)
- [x] Users & Transactions tabs
- [x] Admin user seeding (Bilal Luwemba - 0984664723)

### Meter Monitoring Dashboard ✅
- [x] List user's utility meters with stats
- [x] Monthly usage history with visual bars
- [x] Postpaid vs Prepaid comparison
- [x] Utility rate tiers display
- [x] Energy saving tips

### TV Subscription Dashboard ✅ (NEW)
- [x] Subscription status tracking (active/expiring_soon/expired)
- [x] Subscription selector for multiple accounts
- [x] Statistics (total spent, renewals, most used package)
- [x] Package distribution/history chart
- [x] Renewal recommendation based on history
- [x] Expiring subscriptions alerts
- [x] Renew button integration

### PDF Receipt Download ✅ (NEW)
- [x] Generate PDF receipts for transactions
- [x] Download button in transaction history
- [x] Includes: provider info, amount, token, reference, date
- [x] File format: receipt_{reference}.pdf

### Notifications System ✅ (NEW)
- [x] In-app notifications bell icon
- [x] Notifications dropdown with unread count
- [x] Mark as read / Mark all read
- [x] Payment success/failure notifications (on webhook)
- [x] Subscription expiring notifications (auto-generated)
- [x] Notification settings API
- [x] Configurable expiry reminder days

### Deployment Files ✅
- [x] Dockerfile (multi-stage build)
- [x] docker-compose.yml
- [x] nginx.conf, supervisord.conf
- [x] railway.json
- [x] .env.example

## API Endpoints

### Auth
- POST /api/auth/send-otp
- POST /api/auth/verify-otp
- GET /api/auth/me
- PUT /api/auth/profile

### Admin
- GET /api/admin/analytics
- GET /api/admin/users
- GET /api/admin/transactions
- POST /api/admin/check-expiring-subscriptions

### Meters
- GET /api/meters/list
- GET /api/meters/dashboard/{account_number}
- GET /api/meters/rates/{provider_code}

### Subscriptions (NEW)
- GET /api/subscriptions/dashboard
- GET /api/subscriptions/{account_number}/history

### Notifications (NEW)
- GET /api/notifications
- PUT /api/notifications/{id}/read
- PUT /api/notifications/read-all
- GET /api/notifications/settings
- PUT /api/notifications/settings
- POST /api/notifications/subscribe (push)

### Receipts (NEW)
- GET /api/transactions/{tx_id}/receipt (PDF download)

## Prioritized Backlog

### P0 - Critical (DONE)
- [x] PayChangu payment integration
- [x] Admin Dashboard
- [x] Meter Monitoring Dashboard
- [x] TV Subscription Dashboard
- [x] PDF Receipt Download
- [x] Notifications System

### P1 - High Priority
- [ ] Web Push Notifications (browser push)
- [ ] Transaction search and filtering
- [ ] Email notifications (SendGrid)

### P2 - Medium Priority
- [ ] Biometric authentication (WebAuthn)
- [ ] Multiple language support (Chichewa)
- [ ] Spending analytics charts
- [ ] Airtime/Data bundles (Airtel/TNM)

### P3 - Nice to Have
- [ ] Dark/Light theme toggle
- [ ] Transaction export (CSV)
- [ ] In-app support chat

## Test Credentials
- Admin: 0984664723 (Bilal Luwemba)
- Test User: 0991234567 (John Doe)

## Technical Notes
- PayChangu uses LIVE API keys
- Notifications created on payment webhook
- Subscription expiry check runs on startup
- PDF generated with ReportLab
- All tests passing (100% backend, 100% frontend)
