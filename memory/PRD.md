# My Utilities - Product Requirements Document

## Overview
A comprehensive, multi-language fintech application for utility payments, TV subscriptions, and meter monitoring in Malawi. Features live PayChangu API integrations, extensive offline fallback support, React frontend, FastAPI backend, and a Flutter mobile app.

## Core Features

### 1. Utility Payments
- **Electricity**: ESCOM prepaid tokens
- **Water**: LWB, BWB, NRW water utilities
- **TV Subscriptions**: DStv, GOtv, StarTimes

### 2. Digital Wallet (NEW - Implemented 2026-05-13)
- **Wallet Balance**: Store funds for quick payments
- **Add Funds**: Top up via PayChangu with 4% platform fee
- **Transfer**: Send money to other users (4% fee)
- **Wallet Pay**: Pay bills instantly from wallet balance
- **Auto Top-up**: Set threshold for automatic top-ups
- **Platform Fee**: 4% deducted on all transactions
- **Endpoints**: `/api/wallet`, `/api/wallet/add-funds`, `/api/wallet/transfer`, `/api/wallet/pay`

### 3. Rewards & Loyalty Program (NEW - Implemented 2026-05-13)
- **Points System**: 2% rewards (2 points per K1 spent)
- **Point Value**: Each point worth K0.5 redeemable
- **Referral Program**: +500 points per successful referral
- **Welcome Bonus**: +100 points for new users with referral
- **9 Achievements**: First payment, Regular User, Power User, etc.
- **Leaderboard**: Top users by total points
- **Redemption**: Cash to wallet or discount codes
- **Endpoints**: `/api/rewards/summary`, `/api/rewards/achievements`, `/api/rewards/leaderboard`, `/api/rewards/redeem`

### 4. QR Code System (NEW - Implemented 2026-05-13)
- **Payment QR**: Generate QR for meter payments
- **Token QR**: Share tokens via QR code
- **Scanner**: Scan QR codes for quick payments
- **Meter QR**: Generate QR for any meter number
- **Endpoints**: `/api/qr/generate/payment`, `/api/qr/generate/token`, `/api/qr/scan`, `/api/qr/image/{id}`

### 5. Bill Scheduling & Reminders (NEW - Implemented 2026-05-13)
- **Scheduled Payments**: One-time, daily, weekly, monthly
- **Bill Reminders**: Notifications before due dates
- **Due Date Tracking**: Track payment due dates
- **Calendar View**: Visual calendar of payments
- **Upcoming Payments**: List of upcoming bills
- **Endpoints**: `/api/scheduling/scheduled`, `/api/scheduling/reminders`, `/api/scheduling/calendar`

### 6. Split Bills (NEW - Implemented 2026-05-13)
- **Create Groups**: Invite users by phone number
- **Split Bills**: Equal or custom split amounts
- **Contributions**: Track member payments
- **Auto-Pay**: Pay utility when fully collected
- **Notifications**: Notify members of new bills
- **Endpoints**: `/api/split-bills/groups`, `/api/split-bills/bills`, `/api/split-bills/my-pending`

### 7. Financial Insights (NEW - Implemented 2026-05-13)
- **Spending Dashboard**: Current vs previous month
- **Category Breakdown**: Electricity, water, TV, other
- **Spending Trends**: 6-month historical view
- **Predictions**: Next month estimate
- **Budgets**: Set and track monthly limits
- **Saving Tips**: Personalized recommendations
- **Endpoints**: `/api/insights/dashboard`, `/api/insights/spending-trend`, `/api/insights/predictions`

### 8. Security Enhancements (NEW - Implemented 2026-05-13)
- **Transaction PIN**: Separate PIN for payments
- **2FA**: SMS/Email verification
- **Transaction Limits**: Daily and single transaction limits
- **Fraud Alerts**: Suspicious activity detection
- **Device Management**: View and logout devices
- **Security Events**: Audit log
- **Endpoints**: `/api/security/settings`, `/api/security/2fa/enable`, `/api/security/devices`

### 9. Meter Monitoring
- Real-time balance tracking
- Usage history and analytics
- Low balance alerts

### 10. Smart Automation
- AI-powered usage predictions
- Automated payment suggestions
- Consumption anomaly detection

### 11. Organization/Corporate Payments
- Bulk payments for businesses
- Cheque payment integration
- Employee management

## Technical Stack
- **Frontend**: React, Tailwind CSS, Framer Motion
- **Backend**: FastAPI, Python 3.11
- **Database**: MongoDB (Motor async driver)
- **Mobile**: Flutter/Dart
- **Payments**: PayChangu API (MOCKED in demo mode)

## Platform Fee Structure
- **Fee Rate**: 4% platform fee on all transactions
- **Application**: Fee added to transaction total (amount + 4% = total)
- **Revenue**: Platform keeps 4% of every payment

## Rewards Structure  
- **Earning Rate**: 2% (2 points per K1 spent)
- **Point Value**: K0.5 per point
- **Referral Bonus**: 500 points for referrer, 100 for referee
- **Redemption**: Cash to wallet or discount codes

## API Authentication
- JWT tokens with 24-hour expiry
- PIN-based login (4-6 digits)
- OTP verification for registration

## Test Credentials
- Real account credentials are never stored in documentation.
- Set `TEST_ADMIN_PHONE` / `TEST_ADMIN_PIN` env vars for backend test runs.
- **Flutter Demo (offline mock only)**: Phone: 0999000001, PIN: 0000

## Deployment
- **Production URL**: https://utilities.mw
- **Demo Mode**: Set DEMO_MODE=true in backend/.env for offline testing

---

## Changelog

### 2026-05-13 - Flutter App Major Update
- **Push Notifications**: Added local notification service with payment alerts, low balance warnings, subscription expiry alerts
- **Multi-language Support**: Added English and Chichewa (ny) localizations with ARB files
- **New Screens Added**:
  - `WalletTab` - Digital wallet with balance, add funds, transaction history
  - `RewardsTab` - Points display, achievements, leaderboard, redemption
  - `QRCodeTab` - Generate payment QR codes, scan to pay
  - `InsightsTab` - Spending analytics with pie charts, tips
- **History Tab Enhanced**: Search by reference/meter, filter by status/provider
- **Services Tab Updated**: Quick action cards for Wallet, Rewards, QR, Insights
- **Profile Tab Enhanced**: Working language selector, notification settings with toggle
- **Dependencies Added**: `qr_flutter`, `mobile_scanner`, `fl_chart`, `flutter_local_notifications`, `flutter_localizations`
- **PowerShell Download Script**: Created `download_app.ps1` and `download_app.bat` for easy app download

### 2026-05-13 - Backend Modularization Complete
- **server.py reduced from ~4856 lines to ~144 lines** (97% reduction!)
- All routes now organized in `/app/backend/routes/`:
  - `auth.py` - Authentication (login, register, OTP, PIN reset)
  - `admin.py` - Admin dashboard and analytics
  - `transactions.py` - Transaction management
  - `providers.py` - Utility providers and saved accounts
  - `dashboard.py` - User dashboard stats
  - `monitoring.py` - Real-time meter monitoring
  - `notifications.py` - Push notifications
  - `organizations.py` - Corporate payments
  - `groups.py` - Group payments and beneficiaries
  - `automation.py` - Auto-pay rules
  - `wallet.py` - Digital wallet
  - `rewards.py` - Loyalty program
  - `scheduling.py` - Bill scheduling
  - `qr_codes.py` - QR code generation
  - `split_bills.py` - Split bills
  - `insights.py` - Financial insights
  - `security.py` - Security settings
  - `health.py` - Health check
  - `flutter.py` - Flutter app files
- Fixed relative imports to use absolute imports
- All API endpoints verified working

### 2026-05-13 - Frontend Refactoring Complete
- **App.js reduced from ~4600 lines to ~2300 lines** (50% reduction)
- Extracted 6 page components to `/app/frontend/src/pages/`:
  - `BuyTokenPage.jsx` - Token purchase flow (4 steps)
  - `MeterDashboardPage.jsx` - Meter usage monitoring
  - `SubscriptionDashboardPage.jsx` - TV subscription tracking
  - `RealTimeMonitoringPage.jsx` - Real-time meter monitoring
  - `OrganizationDashboardPage.jsx` - Corporate payment management
  - `SmartAutomationPage.jsx` - Smart automation, groups, security, insights
- Updated `pages/index.js` with all 19 page exports
- All extracted pages verified working via screenshots
- Clean import structure in App.js

### 2026-05-13 - Major Feature Release
- Implemented Digital Wallet with 4% platform fee
- Added Rewards/Loyalty Program with 2% points
- Created QR Code generation and scanning
- Added Bill Scheduling and Reminders
- Implemented Split Bills functionality
- Added Financial Insights dashboard
- Enhanced Security features (2FA, transaction PIN)
- Created frontend pages: WalletPage, RewardsPage, QRCodePage, InsightsPage
- Updated navigation with new menu items
- All 37 backend tests passed (100%)
- All frontend pages verified working

### Previous Updates
- Fixed Flutter compilation errors
- Added offline/demo mode to Flutter app
- Fixed PayChangu webhook issues
- Implemented automatic token generation
- Added PDF receipt downloads
- Global location tracking via OpenStreetMap

---

## Roadmap

### P0 - High Priority
- ~~Complete frontend extraction from App.js~~ DONE
- ~~Full backend route modularization~~ DONE

### P1 - Medium Priority  
- WebAuthn/Passkey biometric authentication
- Transaction search/filtering
- Email OTP integration (needs credentials)

### P2 - Lower Priority
- Push notifications
- Multiple language support
- Advanced reporting
