# My Utilities - Flutter Mobile App

A Flutter mobile app for managing utility payments (electricity, water, TV subscriptions).

## Features

- **Biometric Login** - Fingerprint/Face authentication
- **Location Tags** - Save utility office locations with maps
- **CSV Export** - Export transaction history to CSV
- **Light/Dark Theme** - Matches the web app design exactly
- **Multi-language Ready** - Architecture supports translations

## Project Structure

```
lib/
├── main.dart              # App entry point
├── models/
│   └── models.dart        # Data models (Provider, Transaction, User, etc.)
├── screens/
│   ├── home_screen.dart   # Main dashboard with tabs
│   ├── login_screen.dart  # Login with biometric support
│   ├── register_screen.dart
│   ├── payment_screen.dart
│   ├── location_screen.dart  # Map with location tags
│   └── profile_screen.dart   # Settings & profile
├── services/
│   ├── api_service.dart      # Backend API calls
│   ├── biometric_service.dart
│   ├── location_service.dart
│   └── csv_service.dart
└── utils/
    └── theme.dart         # App theme matching web design
```

## Setup Instructions

### Option 1: Download via PowerShell (Recommended)

1. Create a new Flutter project:
```powershell
cd C:\Users\YourName\AndroidStudioProjects
flutter create my_utilities_app
cd my_utilities_app
```

2. Download all source files:
```powershell
# Create directories
New-Item -ItemType Directory -Force -Path lib\models
New-Item -ItemType Directory -Force -Path lib\screens
New-Item -ItemType Directory -Force -Path lib\services
New-Item -ItemType Directory -Force -Path lib\utils

# Download files
$baseUrl = "https://smartpay-utility.preview.emergentagent.com/api/flutter"

Invoke-WebRequest -Uri "$baseUrl/lib/main.dart" -OutFile "lib\main.dart"
Invoke-WebRequest -Uri "$baseUrl/lib/models/models.dart" -OutFile "lib\models\models.dart"
Invoke-WebRequest -Uri "$baseUrl/lib/screens/home_screen.dart" -OutFile "lib\screens\home_screen.dart"
Invoke-WebRequest -Uri "$baseUrl/lib/screens/login_screen.dart" -OutFile "lib\screens\login_screen.dart"
Invoke-WebRequest -Uri "$baseUrl/lib/screens/register_screen.dart" -OutFile "lib\screens\register_screen.dart"
Invoke-WebRequest -Uri "$baseUrl/lib/screens/payment_screen.dart" -OutFile "lib\screens\payment_screen.dart"
Invoke-WebRequest -Uri "$baseUrl/lib/screens/location_screen.dart" -OutFile "lib\screens\location_screen.dart"
Invoke-WebRequest -Uri "$baseUrl/lib/screens/profile_screen.dart" -OutFile "lib\screens\profile_screen.dart"
Invoke-WebRequest -Uri "$baseUrl/lib/services/api_service.dart" -OutFile "lib\services\api_service.dart"
Invoke-WebRequest -Uri "$baseUrl/lib/services/biometric_service.dart" -OutFile "lib\services\biometric_service.dart"
Invoke-WebRequest -Uri "$baseUrl/lib/services/location_service.dart" -OutFile "lib\services\location_service.dart"
Invoke-WebRequest -Uri "$baseUrl/lib/services/csv_service.dart" -OutFile "lib\services\csv_service.dart"
Invoke-WebRequest -Uri "$baseUrl/lib/utils/theme.dart" -OutFile "lib\utils\theme.dart"
Invoke-WebRequest -Uri "$baseUrl/pubspec.yaml" -OutFile "pubspec.yaml"
```

3. Get dependencies:
```powershell
flutter pub get
```

4. Delete the auto-generated test file (optional):
```powershell
Remove-Item -Path "test\widget_test.dart" -ErrorAction SilentlyContinue
```

5. Run the app:
```powershell
flutter run
```

### Option 2: Manual Setup

1. Create a Flutter project in Android Studio
2. Copy each file from the API endpoints listed at:
   `https://smartpay-utility.preview.emergentagent.com/api/flutter-files`
3. Update pubspec.yaml with the required dependencies
4. Run `flutter pub get`
5. Run the app

## Configuration

### API URL
Edit `lib/services/api_service.dart` line 7:
```dart
static const String baseUrl = 'https://your-backend-url.com/api';
```

### Android Permissions
Add to `android/app/src/main/AndroidManifest.xml`:
```xml
<uses-permission android:name="android.permission.USE_BIOMETRIC"/>
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
<uses-permission android:name="android.permission.INTERNET"/>
```

### iOS Permissions
Add to `ios/Runner/Info.plist`:
```xml
<key>NSFaceIDUsageDescription</key>
<string>We use Face ID for secure login</string>
<key>NSLocationWhenInUseUsageDescription</key>
<string>We need your location for utility office mapping</string>
```

## Test Credentials

- Phone: `0984664723`
- PIN: `7575`

## Dependencies

- `http` - HTTP requests
- `shared_preferences` - Local storage
- `local_auth` - Biometric authentication
- `geolocator` - Location services
- `flutter_map` - OpenStreetMap maps
- `latlong2` - Geographic coordinates
- `path_provider` - File system access
- `share_plus` - Share files/content
