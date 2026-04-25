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
7. Enter OTP verification code (shown in `dev_otp` response)
8. Account created!

### Forgot PIN
1. Click "Forgot PIN?" from login page
2. Enter your email or phone
3. Receive reset code (shown in `dev_otp` response)
4. Enter new PIN
5. Confirm new PIN
6. PIN reset & logged in!

## Email Integration (Pending)
Email service not yet configured. OTPs are currently shown in:
- API response (dev_otp field)
- Backend logs

When email is configured, OTPs will be sent for:
- Registration verification
- PIN reset
- Payment confirmations
- Subscription expiry alerts

## Flutter Mobile App
Use same credentials as web app. Backend URL:
```
https://smartpay-utility.preview.emergentagent.com/api
```

## PayChangu Test Mode
DEMO_MODE is enabled. To use real payments:
1. Set `DEMO_MODE=false` in `/app/backend/.env`
2. Ensure valid `PAYCHANGU_SECRET_KEY` is set
3. Restart backend: `sudo supervisorctl restart backend`
