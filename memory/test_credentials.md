# Test Credentials

## Admin User
- Email/Phone: 0984664723 (or +265984664723)
- Name: Bilal Luwemba
- PIN: **7575**
- Role: Admin

## Test Users
- Phone: 0888123456 / PIN: 1234
- Phone: 0991234567 (John Doe) - use forgot PIN to reset
- Email: newuser@example.com / PIN: 1234

## Contact & Support
- **Support Email**: info@utilitiesmw.com
- **Website**: https://smartpay-utility.preview.emergentagent.com

## Auth Flows

### Login
1. Enter email or phone number
2. Enter your 4-6 digit PIN
3. Click "Login"

### Create Account
1. Click "Create Account" from login page
2. Enter Full Name
3. Enter Email or Phone Number
4. Create PIN (4-6 digits)
5. Confirm PIN
6. Click "Create Account"
7. Enter OTP verification code (sent to email if configured, or shown in `dev_otp` response)
8. Account created!

### Forgot PIN
1. Click "Forgot PIN?" from login page
2. Enter your email or phone
3. Receive reset code (sent to email if configured)
4. Enter new PIN
5. Confirm new PIN
6. PIN reset & logged in!

## Email Configuration Status
- **SMTP Host**: smtp.gmail.com
- **SMTP Port**: 587
- **Sender Email**: info@utilitiesmw.com
- **Status**: Configured but requires App Password

To enable email OTP:
1. Set up Google App Password for info@utilitiesmw.com
2. Update SMTP_PASSWORD in `/app/backend/.env`
3. Restart backend: `sudo supervisorctl restart backend`

Until email is fully configured, OTPs are shown in:
- API response (`dev_otp` field)
- Backend logs

## Flutter Mobile App
Use same credentials as web app. Backend URL:
```
https://smartpay-utility.preview.emergentagent.com/api
```

### Download Flutter App Files
Download the full script:
```powershell
Invoke-WebRequest "https://smartpay-utility.preview.emergentagent.com/api/flutter/download_flutter_app.ps1" -OutFile "download_flutter_app.ps1"
.\download_flutter_app.ps1
```

Or run inline (26 files including new Monitoring, Organization, Smart tabs):
```powershell
$baseUrl = "https://smartpay-utility.preview.emergentagent.com/api/flutter"
$files = @("lib/main.dart","lib/models/models.dart","lib/providers/auth_provider.dart","lib/providers/theme_provider.dart","lib/screens/splash_screen.dart","lib/screens/login_screen.dart","lib/screens/register_screen.dart","lib/screens/forgot_pin_screen.dart","lib/screens/main_screen.dart","lib/screens/home_tab.dart","lib/screens/services_tab.dart","lib/screens/history_tab.dart","lib/screens/subscriptions_tab.dart","lib/screens/profile_tab.dart","lib/screens/buy_token_screen.dart","lib/screens/payment_screen.dart","lib/screens/monitoring_tab.dart","lib/screens/organization_tab.dart","lib/screens/smart_assistant_tab.dart","lib/services/api_service.dart","lib/services/biometric_service.dart","lib/services/location_service.dart","lib/utils/theme.dart","lib/widgets/countdown_timer.dart","pubspec.yaml","README.md")
foreach ($f in $files) { $dir = Split-Path $f; if ($dir) { mkdir $dir -Force | Out-Null }; Invoke-WebRequest "$baseUrl/$f" -OutFile $f }
```

Then run:
```bash
flutter create . --platforms=android,ios
flutter pub get
flutter run
```

## PayChangu Test Mode
DEMO_MODE is disabled by default (live payments). For testing:
1. Set `DEMO_MODE=true` in `/app/backend/.env`
2. Restart backend: `sudo supervisorctl restart backend`
