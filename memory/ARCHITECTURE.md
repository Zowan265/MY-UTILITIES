# SmartPay Utility - Architecture Guide

## Overview
This document describes the codebase architecture and provides guidance for future refactoring.

## Current Structure (Monolith)

### Backend (`/app/backend/server.py`)
**Size**: ~4,500 lines
**Framework**: FastAPI + MongoDB (Motor async driver)

#### Sections (Line Numbers for Reference):
```
Lines 1-74:     Imports & Configuration
Lines 75-475:   Pydantic Models
Lines 476-750:  Helper Functions (OTP, JWT, Email)
Lines 752-860:  Seed Data (Providers, Admin)
Lines 862-1240: Auth Endpoints
Lines 1240-1380: Admin Endpoints
Lines 1381-1500: Provider & Saved Account Endpoints
Lines 1500-1880: Transaction & Payment Endpoints
Lines 1884-2190: PayChangu Bill Payments
Lines 2190-2245: Dashboard Endpoints
Lines 2245-2500: Meter Monitoring Endpoints
Lines 2506-2650: PDF Receipt Generation
Lines 2650-2770: Push Notifications
Lines 2771-2984: TV Subscription Monitoring
Lines 2984-3080: Subscription Expiry Check
Lines 3082-3350: Real-Time Meter Monitoring
Lines 3353-3728: Organization & Cheque Payments
Lines 3729-3913: Smart Automation APIs
Lines 3914-4095: Group/Split Payments
Lines 4097-4150: Trusted Beneficiaries
Lines 4149-4305: Fraud Protection
Lines 4308-4395: Insights Dashboard
Lines 4396-4470: Health, Flutter & Startup
```

### Frontend (`/app/frontend/src/App.js`)
**Size**: ~4,500 lines
**Framework**: React 19 + Tailwind CSS

#### Components (Line Numbers for Reference):
```
Lines 1-17:      Imports
Lines 18-80:     CountdownTimer Component
Lines 81-186:    Translations (EN/NY/DE)
Lines 187-238:   Language & Theme Contexts
Lines 239-330:   API & Auth Setup
Lines 332-453:   LoginPage
Lines 454-720:   RegisterPage
Lines 721-923:   ForgotPINPage
Lines 924-1060:  Layout (Sidebar/Header)
Lines 1061-1196: Dashboard (Home)
Lines 1197-1435: AdminDashboard
Lines 1436-1846: BuyTokenPage
Lines 1847-1940: TransactionItem & HistoryPage
Lines 1941-2249: MeterDashboard
Lines 2250-2579: SubscriptionDashboard
Lines 2580-2836: RealTimeMonitoringDashboard
Lines 2837-3279: OrganizationDashboard
Lines 3280-3769: SmartAutomationDashboard
Lines 3770-3895: NotificationsDropdown
Lines 3896-4053: SavedAccountsPage & AddAccountModal
Lines 4054-4386: ProfilePage & ThemeToggle
Lines 4387-4491: PaymentCallbackPage
Lines 4492-4545: App Router & ToasterWithTheme
```

---

## Target Structure (Modular - For Future Refactoring)

### Backend Structure
```
/app/backend/
├── server.py              # Main app entry, includes routers
├── models/
│   ├── __init__.py
│   └── schemas.py         # All Pydantic models (DONE)
├── routes/
│   ├── __init__.py
│   ├── auth.py            # /api/auth/* endpoints
│   ├── admin.py           # /api/admin/* endpoints
│   ├── providers.py       # /api/providers/* endpoints
│   ├── transactions.py    # /api/transactions/* endpoints
│   ├── payments.py        # /api/paychangu/* endpoints
│   ├── meters.py          # /api/meters/* endpoints
│   ├── monitoring.py      # /api/monitoring/* endpoints
│   ├── organizations.py   # /api/organizations/* endpoints
│   ├── automation.py      # /api/automation/* endpoints
│   ├── groups.py          # /api/groups/* endpoints
│   ├── security.py        # /api/security/* endpoints
│   ├── notifications.py   # /api/notifications/* endpoints
│   ├── subscriptions.py   # /api/subscriptions/* endpoints
│   └── insights.py        # /api/insights/* endpoints
├── services/
│   ├── __init__.py
│   ├── email_service.py   # Email sending (DONE)
│   └── pdf_service.py     # PDF generation (DONE)
└── utils/
    ├── __init__.py
    ├── config.py          # Configuration (DONE)
    ├── database.py        # MongoDB connection (DONE)
    └── auth.py            # JWT/Auth helpers (DONE)
```

### Frontend Structure
```
/app/frontend/src/
├── App.js                 # Main router only
├── App.css                # Global styles
├── contexts/
│   ├── AuthContext.jsx
│   ├── ThemeContext.jsx
│   └── LanguageContext.jsx
├── hooks/
│   └── useApi.js
├── pages/
│   ├── LoginPage.jsx
│   ├── RegisterPage.jsx
│   ├── ForgotPINPage.jsx
│   ├── Dashboard.jsx
│   ├── AdminDashboard.jsx
│   ├── BuyTokenPage.jsx
│   ├── HistoryPage.jsx
│   ├── MeterDashboard.jsx
│   ├── SubscriptionDashboard.jsx
│   ├── MonitoringDashboard.jsx
│   ├── OrganizationDashboard.jsx
│   ├── SmartDashboard.jsx
│   ├── ProfilePage.jsx
│   ├── SavedAccountsPage.jsx
│   └── PaymentCallbackPage.jsx
├── components/
│   ├── Layout.jsx
│   ├── CountdownTimer.jsx
│   ├── TransactionItem.jsx
│   ├── NotificationsDropdown.jsx
│   ├── ThemeToggle.jsx
│   └── ui/               # Shadcn components
└── lib/
    └── translations.js
```

---

## Refactoring Strategy

### Phase 1: Backend (Lower Risk)
1. Models are already extracted to `/app/backend/models/schemas.py`
2. Utils are already extracted to `/app/backend/utils/`
3. Services are already extracted to `/app/backend/services/`
4. Next: Extract routes one by one, test after each extraction

### Phase 2: Frontend (Higher Risk)
1. Extract contexts first (AuthContext, ThemeContext, LanguageContext)
2. Extract shared components (Layout, CountdownTimer, etc.)
3. Extract pages one by one
4. Update imports in App.js

### Testing After Each Step
- Run `curl` tests for backend endpoints
- Run visual tests for frontend
- Use `testing_agent_v3_fork` after major changes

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
