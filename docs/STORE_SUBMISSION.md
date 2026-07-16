# SmartPay Utilities — App Store & Google Play submission guide

App: **SmartPay Utilities**  
Bundle ID: **`com.smartpay.myutilities`**  
Privacy: https://utilities.mw/privacy  
Terms: https://utilities.mw/terms  
Account deletion: https://utilities.mw/account/delete  
Support: support@utilities.mw  

---

## 1. Android upload keystore

### One-time setup

```bash
cd flutter
./scripts/setup-android-keystore.sh
```

Or manually:

```bash
cd flutter/android

# 1. Generate keystore (you will be prompted for passwords — save them securely)
keytool -genkey -v \
  -keystore upload-keystore.jks \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias upload \
  -dname "CN=SmartPay Utilities, OU=Mobile, O=utilities.mw, L=Lilongwe, ST=Central, C=MW"

# 2. Create key.properties from template
cp key.properties.example key.properties
# Edit key.properties with your passwords and storeFile=upload-keystore.jks

# 3. Build release AAB
cd ..
flutter build appbundle --release \
  --dart-define=API_BASE_URL=https://utilities.mw/api \
  --dart-define=USE_LOCAL_BACKEND=false
```

Output: `flutter/build/app/outputs/bundle/release/app-release.aab`

### Play App Signing

1. Upload the first AAB to Play Console → **Release** → **Production** (or internal testing).
2. Google will prompt you to enroll in **Play App Signing** — accept (recommended).
3. Google holds the app signing key; you keep the upload keystore (`upload-keystore.jks`).

**Back up** `upload-keystore.jks` and passwords in a password manager. Loss = cannot update the app.

---

## 2. Google Play Console — Data Safety form

Path: **Play Console → Your app → App content → Data safety**

### Overview questions

| Question | Answer |
|----------|--------|
| Does your app collect or share user data? | **Yes** |
| Is all data encrypted in transit? | **Yes** (HTTPS to utilities.mw) |
| Can users request data deletion? | **Yes** — https://utilities.mw/account/delete |
| Committed to Google Play Families Policy? | **No** (not a kids app) |

### Data types to declare

#### Personal info

| Data type | Collected | Shared | Purpose | Optional? |
|-----------|-----------|--------|---------|-----------|
| **Name** | Yes | Yes (PayChangu, utility providers) | Account management, payment processing | Required for account |
| **Email address** | Yes | Yes (SendGrid OTP, support) | Account management, fraud prevention, communications | Optional at signup (phone-only OK) |
| **Phone number** | Yes | Yes (PayChangu, OTP if SMS added) | Account management, payment processing | Optional at signup (email-only OK) |
| **User IDs** | Yes | No | Account management, analytics (internal) | Required |

#### Financial info

| Data type | Collected | Shared | Purpose |
|-----------|-----------|--------|---------|
| **Purchase history** | Yes | Yes (PayChangu, ESCOM/water/TV providers) | Payment processing, fraud prevention |
| **Other financial info** | Yes (wallet balance, meter numbers) | Yes (payment processors) | App functionality, payment processing |

#### Location

| Data type | Collected | Shared | Purpose | Optional? |
|-----------|-----------|--------|---------|-----------|
| **Approximate location** | Yes | No | App functionality (tag payments) | **Yes** — user grants permission |
| **Precise location** | Yes | No | App functionality (GPS tag on payments) | **Yes** |

Location is processed on-device and sent to your backend when user pays; reverse geocoding uses OpenStreetMap Nominatim (address lookup only).

#### Photos and videos

| Data type | Collected | Shared | Purpose | Optional? |
|-----------|-----------|--------|---------|-----------|
| **Photos** | Yes | No | App functionality (meter OCR) | **Yes** — only when user picks/captures |

OCR runs on-device via Google ML Kit; image is not uploaded unless your backend OCR endpoint is used — declare **Photos** if `/monitoring/meters/{id}/ocr` uploads images.

#### App activity

| Data type | Collected | Shared | Purpose |
|-----------|-----------|--------|---------|
| **App interactions** | Yes (internal) | No | Analytics, fraud prevention |

#### Device or other IDs

| Data type | Collected | Shared | Purpose |
|-----------|-----------|--------|---------|
| **Device or other IDs** | No* | No | — |

\* Unless you add Firebase Analytics / crash reporting later — then update this form.

### Data NOT collected

- Health data  
- Messages (SMS/email content beyond OTP delivery)  
- Web browsing history  
- Contacts  
- Calendar  
- Audio files  
- Files and docs (except meter photos user selects)  
- Biometric templates (Face ID / fingerprint stay on device via `local_auth`)

### Third-party SDKs (disclose in “Data shared” where applicable)

| SDK | Data involved |
|-----|----------------|
| **PayChangu** | Payment amount, reference, phone/email as needed for checkout |
| **SendGrid** | Email for OTP and receipts |
| **Google Play Services Location** | Location (Android) |
| **Google ML Kit** | On-device OCR (photo processed locally) |
| **OpenStreetMap Nominatim** | Lat/lon for address lookup |

### Other Play Console declarations

| Section | Answer |
|---------|--------|
| **Financial features** | Yes — digital wallet, utility bill payments, mobile money via PayChangu |
| **Account deletion URL** | https://utilities.mw/account/delete |
| **Privacy policy URL** | https://utilities.mw/privacy |
| **Target audience** | 18+ / not designed for children |
| **Ads** | No ads |
| **Content rating (IARC)** | Likely **Everyone** or **Teen** (financial transactions — complete questionnaire honestly) |

### Closed testing (personal accounts created after Nov 2023)

- **Testing → Closed testing** → create track → add **12+ testers** by email  
- Testers must stay opted in for **14 consecutive days**  
- Then apply for production access  

---

## 3. App Store Connect — App Privacy (nutrition label)

Path: **App Store Connect → Your app → App Privacy**

### Data linked to the user

#### Contact Info

| Type | Collected | Used for | Linked to identity |
|------|-----------|----------|------------------|
| Name | Yes | App functionality, account | Yes |
| Email | Yes | App functionality, account, customer support | Yes |
| Phone number | Yes | App functionality, account, payment | Yes |

#### Financial Info

| Type | Collected | Used for |
|------|-----------|----------|
| Payment Info | Yes | App functionality (payments via PayChangu — not stored card numbers in-app) |
| Other Financial Info | Yes | Wallet balance, transaction history |

#### Location

| Type | Collected | Used for | Tracking |
|------|-----------|----------|----------|
| Precise Location | Yes | App functionality (optional, when-in-use only) | No |

#### User Content

| Type | Collected | Used for |
|------|-----------|----------|
| Photos or Videos | Yes (optional) | Meter OCR / QR scan |

#### Identifiers

| Type | Collected | Used for |
|------|-----------|----------|
| User ID | Yes | App functionality |

#### Usage Data

| Type | Collected | Used for |
|------|-----------|----------|
| Product Interaction | Yes (internal logs) | Analytics, fraud prevention |

### Data NOT collected for label

- Health & Fitness  
- Sensitive Info  
- Contacts  
- Browsing History  
- Search History  
- Diagnostics (unless you add Crashlytics)  
- **Tracking** across apps/websites: **No**

### Apple-specific checklist

| Item | Value |
|------|-------|
| **Category** | Finance or Utilities |
| **Age rating** | Complete updated questionnaire (financial features → likely 4+ with parental guidance or higher) |
| **Account deletion** | In-app: Profile → Delete Account |
| **Privacy Policy URL** | https://utilities.mw/privacy |
| **Encryption export** | Uses HTTPS only → typically “No” for proprietary encryption beyond standard |
| **Sign in required?** | Yes — provide demo phone + PIN in **App Review Information** |
| **Notes for reviewer** | “PayChangu opens in browser for payment; returns via myutilities:// deep link. Wallet top-up same flow.” |

### Demo credentials for App Review

Create a dedicated test account (not production admin):

```
Phone: [your test number]
PIN: [6-digit test PIN]
```

Add in **App Store Connect → App Review Information → Sign-in required**.

---

## 4. Store listing copy (starter)

### App name
SmartPay Utilities

### Short description (Google Play, 80 chars)
Pay ESCOM, water & TV bills in Malawi. Wallet, tokens, secure PIN login.

### Full description (bullet starter)

```
SmartPay Utilities makes paying utility bills in Malawi simple and secure.

• Buy ESCOM prepaid electricity tokens
• Pay water board bills (LWB, BWB, NRWB)
• Renew DStv, GOtv, and StarTimes
• Digital wallet with PayChangu top-up
• Save meter numbers for quick repeat payments
• Optional location tagging for your records
• Face ID / fingerprint login
• English and Chichewa

Payments are processed securely through PayChangu. Your PIN and biometric data stay protected on your device.

Support: support@utilities.mw
Privacy: https://utilities.mw/privacy
```

### Keywords (App Store, 100 chars max)
utilities,malawi,escom,electricity,water,dstv,paychangu,wallet,bills,tokens

---

## 5. Pre-submit verification

```bash
# iOS archive
cd flutter
flutter build ipa --release \
  --dart-define=API_BASE_URL=https://utilities.mw/api \
  --dart-define=USE_LOCAL_BACKEND=false

# Confirm pages live
curl -I https://utilities.mw/privacy
curl -I https://utilities.mw/account/delete
curl -I https://utilities.mw/terms
```

- [ ] `key.properties` + `upload-keystore.jks` configured  
- [ ] Privacy & deletion pages deployed to production  
- [ ] Demo account created for Apple review  
- [ ] Screenshots: iPhone 6.7" and 6.5" (required); Android phone + 7" tablet  
- [ ] Feature graphic 1024×500 (Google Play)  
- [ ] Financial features declaration completed (both stores)  
