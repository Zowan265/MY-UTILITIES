# SmartPay Utility - Architecture Guide

## Overview
This document describes the codebase architecture and the ongoing modular refactoring.

## Current State (Modular - COMPLETE)

The codebase has been fully refactored from monolith to modular architecture:
- **Backend**: 14 route modules extracted + models/utils/services
- **Frontend**: Contexts/components extracted, pages ready for incremental migration

---

## Backend Structure (COMPLETE)

### Extracted Modules
```
/app/backend/
├── server.py              # Main app (still functional, routes can be migrated)
├── models/
│   ├── __init__.py
│   └── schemas.py         # All 30+ Pydantic models
├── routes/
│   ├── __init__.py        # Exports all 14 routers
│   ├── auth.py            # /api/auth/* (login, register, OTP, PIN)
│   ├── admin.py           # /api/admin/* (analytics, users, transactions)
│   ├── providers.py       # /api/providers/* + saved accounts
│   ├── transactions.py    # /api/transactions/* + payments
│   ├── dashboard.py       # /api/dashboard/* (stats)
│   ├── flutter.py         # /api/flutter/* (file serving)
│   ├── health.py          # /api/health, root
│   ├── monitoring.py      # /api/monitoring/* (real-time meters)
│   ├── automation.py      # /api/automation/* (auto-pay, predictions)
│   ├── groups.py          # /api/groups/* (community payments)
│   ├── security.py        # /api/security/* (fraud, beneficiaries)
│   ├── insights.py        # /api/insights/* (usage analytics)
│   ├── notifications.py   # /api/notifications/* (push, alerts)
│   └── organizations.py   # /api/organizations/* (cheque payments)
├── services/
│   ├── __init__.py
│   ├── email_service.py   # OTP/confirmation emails
│   └── pdf_service.py     # Receipt PDF generation
└── utils/
    ├── __init__.py
    ├── config.py          # Environment configuration
    ├── database.py        # MongoDB connection
    └── auth.py            # JWT/Auth helpers
```

---

## Frontend Structure (COMPLETE)

### Extracted Modules
```
/app/frontend/src/
├── App.js                 # Main app with router (uses extracted components)
├── App.css                # Global styles
├── contexts/
│   ├── index.js           # Exports all contexts
│   ├── AuthContext.jsx    # Auth state management
│   ├── ThemeContext.jsx   # Theme management (light/dark)
│   └── LanguageContext.jsx # i18n management (EN/NY/DE)
├── lib/
│   └── translations.js    # All translations
├── pages/
│   ├── index.js           # Page exports
│   ├── LoginPage.jsx      # Login page
│   ├── RegisterPage.jsx   # Registration with OTP
│   ├── ForgotPINPage.jsx  # PIN reset flow
│   ├── Dashboard.jsx      # Home dashboard
│   ├── HistoryPage.jsx    # Transaction history
│   └── PaymentCallbackPage.jsx # Payment result
├── components/
│   ├── index.js           # Component exports
│   ├── CountdownTimer.jsx # OTP/Payment timer
│   ├── ThemeToggle.jsx    # Light/Dark toggle
│   ├── Layout.jsx         # App wrapper with nav
│   ├── TransactionItem.jsx # Transaction display
│   ├── NotificationsDropdown.jsx # Notifications
│   └── ui/                # Shadcn components
└── hooks/                 # Custom hooks (ready)
```

### Pages Still in App.js (Can Be Extracted)
- AdminDashboard
- BuyTokenPage
- MeterDashboard
- SubscriptionDashboard
- MonitoringDashboard
- OrganizationDashboard
- SmartDashboard
- ProfilePage
- SavedAccountsPage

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
