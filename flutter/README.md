# My Utilities - Flutter App

A Flutter mobile application for utility payments in Malawi.

## Features

- 🔐 PIN-based authentication
- ⚡ Buy electricity tokens (ESCOM)
- 💧 Pay water bills (LWB, BWB, NRWB)
- 📺 Renew TV subscriptions (DStv, GOtv)
- 📜 Transaction history
- 👤 User profile management

## Prerequisites

1. **Flutter SDK** (3.0.0 or higher)
   - Download: https://docs.flutter.dev/get-started/install

2. **Android Studio** (for Android development)
   - Download: https://developer.android.com/studio

3. **Xcode** (for iOS development, macOS only)
   - Download from Mac App Store

## Setup Instructions

### Step 1: Create Flutter Project

```bash
flutter create my_utilities
cd my_utilities
```

### Step 2: Replace Files

1. Replace `lib/main.dart` with the provided `main.dart`
2. Replace `pubspec.yaml` with the provided `pubspec.yaml`

### Step 3: Install Dependencies

```bash
flutter pub get
```

### Step 4: Configure API URL

In `lib/main.dart`, update the `baseUrl` in the `ApiService` class:

```dart
class ApiService {
  // For production
  static const String baseUrl = 'https://your-backend-url.com/api';
  
  // For Android emulator (localhost)
  // static const String baseUrl = 'http://10.0.2.2:8001/api';
  
  // For iOS simulator (localhost)
  // static const String baseUrl = 'http://localhost:8001/api';
}
```

### Step 5: Run the App

```bash
# For Android
flutter run

# For iOS
flutter run -d ios

# For specific device
flutter devices  # List devices
flutter run -d <device_id>
```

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

### iOS (requires macOS)

```bash
flutter build ios --release
```

Then open `ios/Runner.xcworkspace` in Xcode and archive.

## Project Structure

```
lib/
├── main.dart          # Main app file with all screens
│   ├── ApiService     # HTTP API calls
│   ├── AuthProvider   # Authentication state
│   ├── LandingPage    # Welcome screen
│   ├── LoginPage      # Login screen
│   ├── RegisterPage   # Registration screen
│   ├── MainNavigation # Bottom navigation
│   ├── HomePage       # Dashboard
│   ├── BuyTokenPage   # Provider selection
│   ├── BuyTokenFormPage # Payment form
│   ├── HistoryPage    # Transaction history
│   └── ProfilePage    # User profile
```

## Demo Credentials

- **Phone:** 0984664723
- **PIN:** 7575

## API Endpoints Used

| Endpoint | Method | Description |
|----------|--------|-------------|
| `/auth/login` | POST | Login with phone/email + PIN |
| `/auth/register` | POST | Create new account |
| `/auth/me` | GET | Get current user profile |
| `/providers` | GET | List all providers |
| `/transactions` | GET | Get user transactions |
| `/transactions` | POST | Create new transaction |
| `/payments/initiate` | POST | Initiate payment |
| `/accounts` | GET | Get saved accounts |

## Customization

### Change Primary Color

In `main.dart`, update the theme:

```dart
theme: ThemeData(
  primaryColor: const Color(0xFF7C3AED),  // Change this
  // ...
),
```

### Add Custom Fonts

1. Add font files to `assets/fonts/`
2. Uncomment the fonts section in `pubspec.yaml`
3. Run `flutter pub get`

## Troubleshooting

### "Gradle build failed"
```bash
cd android
./gradlew clean
cd ..
flutter clean
flutter pub get
flutter run
```

### "CocoaPods not found" (iOS)
```bash
sudo gem install cocoapods
cd ios
pod install
cd ..
```

### "Connection refused" on emulator
- Android: Use `http://10.0.2.2:8001/api`
- iOS: Use `http://localhost:8001/api`

## License

MIT License - Feel free to use and modify.
