# My Utilities - Flutter Mobile App

A cross-platform mobile app for utility payments in Malawi. Pay electricity, water, and TV subscriptions with biometric login and PayChangu integration.

## Features

- 🔐 **Secure PIN-based authentication** with biometric (Face ID/Fingerprint) support
- ⚡ **Electricity token purchase** (ESCOM)
- 💧 **Water bill payments** (Water Boards)
- 📺 **TV subscription management** (DStv/GOtv)
- 📍 **Location tagging** for payments
- ⏱️ **2-minute countdown timers** for OTP and payments
- 🌓 **Light/Dark theme** support
- 💳 **PayChangu payment integration**

## Prerequisites

Before you begin, ensure you have the following installed on your machine:

### Required Software

1. **Flutter SDK** (3.0.0 or higher)
   - Download from: https://docs.flutter.dev/get-started/install
   - Add to PATH

2. **Android Studio** (for Android development)
   - Download from: https://developer.android.com/studio
   - Install Android SDK (API 34 recommended)
   - Install Android SDK Command-line Tools
   - Install Android SDK Build-Tools

3. **Xcode** (for iOS development - macOS only)
   - Download from Mac App Store
   - Install Xcode Command Line Tools: `xcode-select --install`

4. **Git**

### Verify Installation

Run these commands to verify your setup:

```bash
flutter doctor -v
```

This should show ✓ for Flutter, Android toolchain, and Xcode (on macOS).

---

## Quick Setup (Download from Server)

Since copying Dart code can sometimes cause encoding issues, we provide a PowerShell script to download all files directly from the backend server.

### Step 1: Create Project Folder

```powershell
# Open PowerShell as Administrator
cd C:\Users\YourName\Projects   # or wherever you want the project
mkdir my_utilities
cd my_utilities
```

### Step 2: Run Download Script

Copy and paste this entire PowerShell script:

```powershell
# ============================================
# My Utilities Flutter App - Download Script
# ============================================

$baseUrl = "http://localhost:8001/api/flutter"

# Files to download (organized by directory)
$files = @(
    # Main app file
    "lib/main.dart",
    
    # Models
    "lib/models/models.dart",
    
    # Providers (State Management)
    "lib/providers/auth_provider.dart",
    "lib/providers/theme_provider.dart",
    
    # Screens
    "lib/screens/splash_screen.dart",
    "lib/screens/login_screen.dart",
    "lib/screens/register_screen.dart",
    "lib/screens/forgot_pin_screen.dart",
    "lib/screens/main_screen.dart",
    "lib/screens/home_tab.dart",
    "lib/screens/services_tab.dart",
    "lib/screens/history_tab.dart",
    "lib/screens/subscriptions_tab.dart",
    "lib/screens/profile_tab.dart",
    "lib/screens/buy_token_screen.dart",
    "lib/screens/payment_screen.dart",
    
    # Services
    "lib/services/api_service.dart",
    "lib/services/biometric_service.dart",
    "lib/services/location_service.dart",
    
    # Utilities
    "lib/utils/theme.dart",
    
    # Widgets
    "lib/widgets/countdown_timer.dart",
    
    # Configuration
    "pubspec.yaml"
)

Write-Host "========================================" -ForegroundColor Cyan
Write-Host " My Utilities - Flutter App Downloader" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

foreach ($file in $files) {
    $url = "$baseUrl/$file"
    $localPath = $file
    
    # Create directory if it doesn't exist
    $directory = Split-Path -Parent $localPath
    if ($directory -and !(Test-Path $directory)) {
        New-Item -ItemType Directory -Path $directory -Force | Out-Null
    }
    
    Write-Host "Downloading: $file ... " -NoNewline
    
    try {
        Invoke-WebRequest -Uri $url -OutFile $localPath -UseBasicParsing
        Write-Host "OK" -ForegroundColor Green
    } catch {
        Write-Host "FAILED" -ForegroundColor Red
        Write-Host "  Error: $($_.Exception.Message)" -ForegroundColor Yellow
    }
}

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host " Download Complete!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Next steps:" -ForegroundColor Yellow
Write-Host "  1. Run: flutter create . --platforms=android,ios"
Write-Host "  2. Run: flutter pub get"
Write-Host "  3. Copy AndroidManifest.xml and Info.plist (see README)"
Write-Host "  4. Run: flutter run"
Write-Host ""
```

### Step 3: Initialize Flutter Project

After downloading, run these commands:

```bash
# Initialize Flutter project structure
flutter create . --platforms=android,ios

# Get dependencies
flutter pub get
```

### Step 4: Configure Platform Files

#### Android Configuration

Replace `android/app/src/main/AndroidManifest.xml` with:

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    package="com.example.my_utilities">
    
    <!-- Permissions -->
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
    <uses-permission android:name="android.permission.USE_BIOMETRIC" />
    <uses-permission android:name="android.permission.USE_FINGERPRINT" />
    <uses-permission android:name="android.permission.VIBRATE" />
    
    <!-- Feature declarations (optional) -->
    <uses-feature android:name="android.hardware.location" android:required="false" />
    <uses-feature android:name="android.hardware.fingerprint" android:required="false" />
    
    <!-- URL queries for Android 11+ -->
    <queries>
        <intent>
            <action android:name="android.intent.action.VIEW" />
            <data android:scheme="https" />
        </intent>
    </queries>

    <application
        android:label="My Utilities"
        android:name="${applicationName}"
        android:icon="@mipmap/ic_launcher"
        android:usesCleartextTraffic="true">
        
        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:launchMode="singleTop"
            android:theme="@style/LaunchTheme"
            android:configChanges="orientation|keyboardHidden|keyboard|screenSize|smallestScreenSize|locale|layoutDirection|fontScale|screenLayout|density|uiMode"
            android:hardwareAccelerated="true"
            android:windowSoftInputMode="adjustResize">
            
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>
        
        <meta-data
            android:name="flutterEmbedding"
            android:value="2" />
    </application>
</manifest>
```

Update `android/app/build.gradle`:
- Set `minSdkVersion 21`
- Set `compileSdkVersion 34`
- Set `targetSdkVersion 34`

#### iOS Configuration (macOS only)

Update `ios/Runner/Info.plist` to add these keys:

```xml
<!-- Location -->
<key>NSLocationWhenInUseUsageDescription</key>
<string>My Utilities needs your location to tag utility payments.</string>

<!-- Face ID -->
<key>NSFaceIDUsageDescription</key>
<string>My Utilities uses Face ID for secure login.</string>
```

---

## Running the App

### Android Emulator

```bash
# List available emulators
flutter emulators

# Launch emulator
flutter emulators --launch <emulator_id>

# Run app
flutter run
```

### Physical Android Device

1. Enable Developer Options on your device
2. Enable USB Debugging
3. Connect via USB
4. Run: `flutter run`

### macOS Desktop (native Mac app)

The project includes a **macOS** target so you can run and build from Xcode on your Mac.

**One-time setup:**

```bash
cd flutter
./scripts/setup-macos.sh
```

Add the project `bin` folder to your PATH so Flutter finds CocoaPods (or use the run script):

```bash
export PATH="$(pwd)/bin:$PATH"
```

**Run on macOS:**

```bash
./scripts/run-macos.sh
# or: flutter run -d macos
```

**Open in Xcode:**

```bash
open macos/Runner.xcworkspace
```

**Release build:**

```bash
flutter build macos --release
```

Output: `build/macos/Build/Products/Release/my_utilities.app`

> **Note:** QR camera scanning is mobile-only. On macOS you can still generate and share QR codes. Touch ID works via `local_auth` on supported Macs.

### iOS Simulator (macOS only)

```bash
# Open iOS Simulator
open -a Simulator

# Run app (ensure flutter/bin is on PATH for CocoaPods)
export PATH="$(pwd)/bin:$PATH"
flutter run -d ios
```

**Open iOS project in Xcode:**

```bash
open ios/Runner.xcworkspace
```

### Chrome (for web testing)

```bash
flutter run -d chrome
```

---

## Project Structure

```
my_utilities/
├── lib/
│   ├── main.dart              # App entry point
│   ├── models/
│   │   └── models.dart        # Data models
│   ├── providers/
│   │   ├── auth_provider.dart # Authentication state
│   │   └── theme_provider.dart # Theme state
│   ├── screens/
│   │   ├── splash_screen.dart
│   │   ├── login_screen.dart
│   │   ├── register_screen.dart
│   │   ├── forgot_pin_screen.dart
│   │   ├── main_screen.dart   # Bottom nav container
│   │   ├── home_tab.dart      # Dashboard
│   │   ├── services_tab.dart  # Provider selection
│   │   ├── history_tab.dart   # Transaction history
│   │   ├── subscriptions_tab.dart
│   │   ├── profile_tab.dart
│   │   ├── buy_token_screen.dart
│   │   └── payment_screen.dart
│   ├── services/
│   │   ├── api_service.dart   # Backend API calls
│   │   ├── biometric_service.dart
│   │   └── location_service.dart
│   ├── utils/
│   │   └── theme.dart         # Colors & themes
│   └── widgets/
│       └── countdown_timer.dart
├── pubspec.yaml
├── android/                   # Android-specific config
├── ios/                       # iOS-specific config (Xcode)
├── macos/                     # macOS desktop config (Xcode)
├── Gemfile                    # CocoaPods via Bundler (macOS/iOS plugins)
└── scripts/
    ├── setup-macos.sh         # One-time macOS/Xcode setup
    └── run-macos.sh           # Run on macOS
```

---

## Dependencies

The following packages are used:

| Package | Purpose |
|---------|---------|
| `provider` | State management |
| `http` | HTTP requests |
| `flutter_secure_storage` | Secure credential storage |
| `shared_preferences` | User preferences |
| `local_auth` | Biometric authentication |
| `geolocator` | Location services |
| `permission_handler` | Permission management |
| `url_launcher` | Open payment links |
| `intl` | Date formatting |

---

## Backend Configuration

The app connects to:
```
https://utilities.mw/api
```

To change the backend URL, edit `lib/services/api_service.dart`:

```dart
static const String baseUrl = 'YOUR_BACKEND_URL/api';
```

For local development:
- Android Emulator: `http://10.0.2.2:8001/api`
- iOS Simulator: `http://localhost:8001/api`

---

## Test Credentials

- Real account credentials are never documented. Test credentials come from
  environment variables and are never committed to the repo.
- **Offline demo (mock, debug builds only)**: supply credentials at build time via
  `--dart-define=DEMO_ADMIN_PHONE=... --dart-define=DEMO_ADMIN_PIN=...`
  (and the `DEMO_USER_*` equivalents). With no dart-defines set, the offline demo
  login card is hidden and no PINs are embedded in the app.

---

## Troubleshooting

### "SDK not found" error
```bash
flutter doctor --android-licenses
```

### Build errors on Android
```bash
cd android
./gradlew clean
cd ..
flutter clean
flutter pub get
flutter run
```

### iOS build errors
```bash
cd ios
pod install
cd ..
flutter clean
flutter run
```

### Location permission issues
- Android: Check AndroidManifest.xml permissions
- iOS: Check Info.plist keys

---

## Building for Release

### Android APK
```bash
flutter build apk --release
```
Output: `build/app/outputs/flutter-apk/app-release.apk`

### Android App Bundle (for Play Store)
```bash
flutter build appbundle --release
```

### iOS (requires macOS + Xcode)
```bash
export PATH="$(pwd)/bin:$PATH"
flutter build ios --release
```

### macOS Desktop
```bash
export PATH="$(pwd)/bin:$PATH"
flutter build macos --release
```

---

## Support

For issues or questions, contact the development team.

---

*Built with Flutter ❤️*
