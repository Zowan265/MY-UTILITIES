# SmartPay Utility - Architecture Guide

## Overview
This document describes the codebase architecture and the ongoing modular refactoring.

## Current State (Hybrid)

The codebase is transitioning from a monolith to a modular architecture. Currently:
- **Backend**: Monolith `server.py` (4470 lines) with extracted modules ready for migration
- **Frontend**: Monolith `App.js` (4546 lines) with extracted contexts/components ready for migration

---

## Backend Structure

### Extracted Modules (Ready for Use)
```
/app/backend/
├── models/
│   ├── __init__.py
│   └── schemas.py         # All Pydantic models (400+ lines)
├── routes/
│   ├── __init__.py        # Exports all routers
│   ├── auth.py            # Auth endpoints (350 lines)
│   ├── admin.py           # Admin endpoints (120 lines)
│   ├── providers.py       # Provider endpoints (70 lines)
│   ├── transactions.py    # Transaction/Payment endpoints (400 lines)
│   ├── dashboard.py       # Dashboard stats (60 lines)
│   ├── flutter.py         # Flutter file serving (50 lines)
│   └── health.py          # Health endpoints (20 lines)
├── services/
│   ├── __init__.py
│   ├── email_service.py   # Email sending (200 lines)
│   └── pdf_service.py     # PDF generation (120 lines)
└── utils/
    ├── __init__.py
    ├── config.py          # Configuration (40 lines)
    ├── database.py        # MongoDB connection (10 lines)
    └── auth.py            # JWT/Auth helpers (60 lines)
```

### Still in Monolith (`server.py`)
The following sections remain in `server.py` and need extraction:
- PayChangu Bill Payments (lines 1884-2186)
- Meter Monitoring (lines 2245-2500)
- PDF Receipt endpoint (uses extracted service)
- Push Notifications (lines 2650-2770)
- TV Subscription Monitoring (lines 2771-2984)
- Real-Time Meter Monitoring (lines 3082-3350)
- Organization & Cheque Payments (lines 3353-3728)
- Smart Automation APIs (lines 3729-3913)
- Group/Split Payments (lines 3914-4095)
- Trusted Beneficiaries (lines 4097-4150)
- Fraud Protection (lines 4149-4305)
- Insights Dashboard (lines 4308-4395)
- Seed Data functions

---

## Frontend Structure

### Extracted Modules (Ready for Use)
```
/app/frontend/src/
├── contexts/
│   ├── index.js           # Exports all contexts
│   ├── AuthContext.jsx    # Auth state management
│   ├── ThemeContext.jsx   # Theme management
│   └── LanguageContext.jsx # i18n management
├── lib/
│   └── translations.js    # EN/NY/DE translations
├── components/
│   ├── CountdownTimer.jsx # OTP/Payment timer
│   ├── ThemeToggle.jsx    # Light/Dark toggle
│   └── ui/                # Shadcn components
└── App.js                 # Main app (still monolith)
```

### Components Still in `App.js` (Need Extraction)
- LoginPage (lines 332-453)
- RegisterPage (lines 454-720)
- ForgotPINPage (lines 721-923)
- Layout (lines 924-1060)
- Dashboard (lines 1061-1196)
- AdminDashboard (lines 1197-1435)
- BuyTokenPage (lines 1436-1846)
- TransactionItem (lines 1847-1908)
- HistoryPage (lines 1909-1940)
- MeterDashboard (lines 1941-2249)
- SubscriptionDashboard (lines 2250-2579)
- RealTimeMonitoringDashboard (lines 2580-2836)
- OrganizationDashboard (lines 2837-3279)
- SmartAutomationDashboard (lines 3280-3769)
- NotificationsDropdown (lines 3770-3895)
- SavedAccountsPage (lines 3896-3982)
- AddAccountModal (lines 3983-4053)
- ProfilePage (lines 4054-4361)
- PaymentCallbackPage (lines 4387-4491)

---

## API Endpoints Reference

### Auth
- POST /api/auth/login
- POST /api/auth/register
- POST /api/auth/verify-otp
- POST /api/auth/forgot-pin
- POST /api/auth/reset-pin
- GET /api/auth/me

### Admin
- GET /api/admin/analytics
- GET /api/admin/users
- GET /api/admin/transactions

### Providers
- GET /api/providers
- GET /api/providers/{code}

### Transactions
- POST /api/transactions
- GET /api/transactions
- GET /api/transactions/{id}

### Payments (PayChangu)
- GET /api/paychangu/billers
- POST /api/paychangu/validate
- POST /api/paychangu/pay-bill
- POST /api/payments/initiate
- POST /api/payments/webhook

### Meters
- GET /api/meters/list
- GET /api/meters/dashboard/{account}

### Monitoring
- GET /api/monitoring/meters
- GET /api/monitoring/dashboard
- GET /api/monitoring/alerts
- POST /api/monitoring/meters

### Organizations
- GET /api/organizations
- GET /api/organizations/my
- POST /api/organizations
- POST /api/organizations/{id}/cheque-payment

### Automation
- GET /api/automation/auto-pay-rules
- POST /api/automation/auto-pay-rules
- GET /api/automation/reminders
- GET /api/automation/predictions

### Groups
- GET /api/groups
- POST /api/groups
- POST /api/groups/{id}/contribute

### Security
- GET /api/security/fraud-alerts
- GET /api/security/settings
- PUT /api/security/settings
- GET /api/security/beneficiaries

### Insights
- GET /api/insights/dashboard
- GET /api/insights/by-provider

### Subscriptions
- GET /api/subscriptions/dashboard
- GET /api/subscriptions/{account}/history

### Notifications
- GET /api/notifications
- PUT /api/notifications/{id}/read
- PUT /api/notifications/read-all

### Flutter
- GET /api/flutter-files
- GET /api/flutter/{path}

---

## Database Collections

- `users` - User accounts
- `otp_codes` - OTP verification codes
- `providers` - Utility providers
- `saved_accounts` - User's saved meter numbers
- `transactions` - Payment transactions
- `notifications` - User notifications
- `notification_settings` - Push notification preferences
- `meter_readings` - Real-time meter readings
- `meter_alerts` - Meter alert configurations
- `organizations` - Registered organizations
- `organization_meters` - Organization meter mappings
- `cheque_requests` - Cheque payment requests
- `auto_pay_rules` - Smart automation rules
- `smart_reminders` - AI-generated reminders
- `payment_groups` - Group payment configurations
- `group_contributions` - Group payment contributions
- `trusted_beneficiaries` - Trusted meter numbers
- `fraud_alerts` - Fraud detection alerts
- `security_settings` - User security preferences
