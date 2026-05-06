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
- [x] **PayChangu Bills API integration (LIVE)**
  - Billers endpoint: ESCOM, LLWB, MASM, MRA
  - Account validation before payment
  - Payment redirect to PayChangu checkout
- [x] Token generation (20-digit)
- [x] Account validation step with visual feedback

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

### Light/Dark Theme ✅
- [x] Theme toggle in sidebar
- [x] Light mode as default
- [x] CSS variables for all theme colors
- [x] Persisted to localStorage

### Multi-Language Support ✅
- [x] English (en) - default
- [x] Chichewa (ny) - Malawian language
- [x] Deutsch (de) - German
- [x] Language selector in Profile settings
- [x] Persisted to localStorage

## API Endpoints

### Auth
- POST /api/auth/login (identifier + PIN)
- POST /api/auth/register (email/phone + full_name + PIN)
- POST /api/auth/request-otp (for registration/recovery)
- POST /api/auth/verify-otp
- POST /api/auth/forgot-pin
- POST /api/auth/reset-pin
- GET /api/auth/me
- PUT /api/auth/profile
- PUT /api/auth/change-pin

### PayChangu Bills API ✅ (NEW)
- GET /api/paychangu/billers (returns ESCOM, LLWB, MASM, MRA)
- POST /api/paychangu/validate (biller_id, account_number, amount?)
- POST /api/paychangu/pay-bill (direct bill payment)
- GET /api/paychangu/bill-details/{biller_id}/{account_number}
- POST /api/paychangu/sync-billers (sync with PayChangu)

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
- [x] PayChangu Bills API integration (ESCOM, Water Boards, MRA)
- [x] PIN-based authentication (Email/Phone + PIN)
- [x] Admin Dashboard
- [x] Meter Monitoring Dashboard
- [x] TV Subscription Dashboard
- [x] PDF Receipt Download
- [x] Notifications System
- [x] Light/Dark Theme Toggle
- [x] Multi-Language Support (EN/NY/DE)
- [x] **Flutter Mobile App (iOS/Android)** - COMPLETED April 2026
  - Biometric login (Face ID, Touch ID, Fingerprint)
  - Location tagging for payments
  - PayChangu payment integration with URL launcher
  - 2-minute countdown timers for OTP and payments
  - Full UI parity with web app
- [x] **Real-Time Meter Monitoring** - COMPLETED December 2026
  - View all registered meters with balance/usage
  - Low balance alerts (configurable thresholds)
  - Meter activity history
- [x] **Organization Cheque Payments** - COMPLETED December 2026
  - Register organizations with workflow approval
  - Cheque payment processing
  - Bulk utility purchases for organizations
- [x] **Smart Automation Dashboard** - COMPLETED December 2026
  - Auto-Pay rules (trigger payments at low balance)
  - AI spending predictions and trends
  - Smart reminders for bills
- [x] **Community/Group Payments** - COMPLETED December 2026
  - Create payment groups
  - Group contributions and split payments
  - Group payment history
- [x] **Utility Usage Insights** - COMPLETED December 2026
  - Total spent analytics by provider
  - Average transaction insights
  - Cost saving tips
- [x] **Fraud Protection** - COMPLETED December 2026
  - Fraud alerts dashboard
  - Security settings (2FA, transaction limits)
  - Trusted beneficiaries list

### P1 - High Priority
- [x] **Codebase Refactoring - COMPLETE** (December 2026)
  - Backend: Extracted 14 route modules + models/ + utils/ + services/
  - Frontend: Extracted contexts/, lib/translations.js, components/, pages/
  - Architecture fully documented in /app/memory/ARCHITECTURE.md
  - Monoliths preserved, modular structure ready for production use
- [ ] Email OTP integration (BLOCKED - waiting for user SMTP credentials)
- [ ] Web Push Notifications (browser push)
- [ ] Transaction search and filtering

### P2 - Medium Priority
- [ ] Biometric authentication on web (WebAuthn/Passkeys) - UI toggle exists, backend not implemented
- [ ] Spending analytics charts
- [ ] Airtime/Data bundles (Airtel/TNM)
- [ ] Transaction export (CSV)

### P3 - Nice to Have
- [ ] In-app support chat
- [ ] Referral system

## Flutter Mobile App Structure

```
/app/flutter/
├── lib/
│   ├── main.dart              # App entry point
│   ├── models/models.dart     # Data models
│   ├── providers/             # State management
│   │   ├── auth_provider.dart
│   │   └── theme_provider.dart
│   ├── screens/               # UI screens (15 total)
│   │   ├── splash_screen.dart
│   │   ├── login_screen.dart
│   │   ├── register_screen.dart
│   │   ├── forgot_pin_screen.dart
│   │   ├── main_screen.dart
│   │   ├── home_tab.dart
│   │   ├── services_tab.dart
│   │   ├── history_tab.dart
│   │   ├── subscriptions_tab.dart
│   │   ├── profile_tab.dart
│   │   ├── buy_token_screen.dart
│   │   ├── payment_screen.dart
│   │   ├── monitoring_tab.dart       # NEW: Real-time meter monitoring
│   │   ├── organization_tab.dart     # NEW: Organization payments
│   │   └── smart_assistant_tab.dart  # NEW: Smart automation dashboard
│   ├── services/
│   │   ├── api_service.dart
│   │   ├── biometric_service.dart
│   │   └── location_service.dart
│   ├── utils/theme.dart
│   └── widgets/countdown_timer.dart
├── pubspec.yaml
├── download_flutter_app.ps1   # PowerShell download script
├── android/                   # Android config with permissions
├── ios/                       # iOS config with Info.plist
└── README.md                  # Setup instructions
```

## Flutter Download Endpoint
- `GET /api/flutter-files` - Lists all Flutter source files
- `GET /api/flutter/{path}` - Downloads specific file
- `GET /api/flutter/download_flutter_app.ps1` - PowerShell download script

## New API Endpoints (December 2026)

### Monitoring APIs
- GET /api/monitoring/meters - List user's meters
- GET /api/monitoring/dashboard - Full monitoring dashboard data
- GET /api/monitoring/alerts - Get meter alerts
- POST /api/monitoring/meters - Register new meter

### Organization APIs
- GET /api/organizations - List all organizations
- GET /api/organizations/my - User's organizations
- POST /api/organizations - Create organization
- POST /api/organizations/{id}/cheque-payment - Submit cheque payment

### Smart Automation APIs
- GET /api/automation/auto-pay-rules - Get user's auto-pay rules
- POST /api/automation/auto-pay-rules - Create auto-pay rule
- GET /api/automation/reminders - Get smart reminders
- GET /api/automation/predictions - Get spending predictions

### Community/Group APIs
- GET /api/groups - List user's groups
- POST /api/groups - Create payment group
- POST /api/groups/{id}/contribute - Add contribution

### Insights APIs
- GET /api/insights/dashboard - Usage insights dashboard
- GET /api/insights/by-provider - Breakdown by provider

### Security APIs
- GET /api/security/fraud-alerts - Get fraud alerts
- GET /api/security/settings - Get security settings
- PUT /api/security/settings - Update security settings
- GET /api/security/beneficiaries - Get trusted beneficiaries
- POST /api/security/beneficiaries - Add trusted beneficiary

## Test Credentials
- **Admin**: Phone 0984664723, PIN 7575 (Bilal Luwemba)
- **Test User**: Phone 0888123456, PIN 1234
- **Email User**: newuser@example.com, PIN 1234

## Technical Notes
- PayChangu Bills API uses LIVE API keys (configured in backend/.env)
- Email OTP is MOCKED (logs to console, awaiting email credentials)
- Billers supported: ESCOM (electricity), LLWB (Lilongwe Water), MASM (insurance), MRA (tax)
- Payment flow: validate account → create transaction → redirect to PayChangu checkout
- Notifications created on payment webhook
- Subscription expiry check runs on startup
- PDF receipts generated with ReportLab
- Flutter app uses same API endpoints as web app
- Location services work on both iOS (CoreLocation) and Android (Geolocator)
- Biometric auth uses local_auth package (platform-agnostic)
