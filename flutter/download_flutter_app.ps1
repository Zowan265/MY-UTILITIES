# ============================================
# My Utilities Flutter App - Complete Download Script
# Version 2.0 - With Monitoring & Corporate Features
# ============================================
# 
# This script downloads the complete Flutter app source code
# from the backend server to avoid copy-paste encoding issues.
#
# USAGE:
# 1. Open PowerShell as Administrator
# 2. Navigate to your project folder: cd C:\Users\YourName\Projects\my_utilities
# 3. Paste and run this entire script
# 4. After download, run: flutter create . --platforms=android,ios
# 5. Then run: flutter pub get
# 6. Finally: flutter run
#
# ============================================

$baseUrl = "https://smartpay-utility.preview.emergentagent.com/api/flutter"

# Complete list of all Flutter app files
$files = @(
    # Main entry point
    "lib/main.dart",
    
    # Models
    "lib/models/models.dart",
    
    # Providers (State Management)
    "lib/providers/auth_provider.dart",
    "lib/providers/theme_provider.dart",
    
    # Screens - Authentication
    "lib/screens/splash_screen.dart",
    "lib/screens/login_screen.dart",
    "lib/screens/register_screen.dart",
    "lib/screens/forgot_pin_screen.dart",
    
    # Screens - Main App
    "lib/screens/main_screen.dart",
    "lib/screens/home_tab.dart",
    "lib/screens/services_tab.dart",
    "lib/screens/history_tab.dart",
    "lib/screens/subscriptions_tab.dart",
    "lib/screens/profile_tab.dart",
    
    # Screens - Payments
    "lib/screens/buy_token_screen.dart",
    "lib/screens/payment_screen.dart",
    
    # Screens - NEW: Real-Time Monitoring
    "lib/screens/monitoring_tab.dart",
    
    # Screens - NEW: Organization/Corporate Payments
    "lib/screens/organization_tab.dart",
    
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

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host " My Utilities - Flutter App Downloader" -ForegroundColor Cyan
Write-Host " Version 2.0 - Full Featured" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Features included:" -ForegroundColor Yellow
Write-Host "  - Biometric Login (Face ID / Fingerprint)"
Write-Host "  - Real-Time Meter Monitoring"
Write-Host "  - Corporate Cheque Payments"
Write-Host "  - PayChangu Payment Integration"
Write-Host "  - Location Services (iOS & Android)"
Write-Host ""
Write-Host "Downloading $($files.Count) files..." -ForegroundColor Green
Write-Host ""

$successCount = 0
$failCount = 0

foreach ($file in $files) {
    $url = "$baseUrl/$file"
    $localPath = $file
    
    # Create directory if it doesn't exist
    $directory = Split-Path -Parent $localPath
    if ($directory -and !(Test-Path $directory)) {
        New-Item -ItemType Directory -Path $directory -Force | Out-Null
    }
    
    Write-Host "  Downloading: $file ... " -NoNewline
    
    try {
        Invoke-WebRequest -Uri $url -OutFile $localPath -UseBasicParsing -ErrorAction Stop
        Write-Host "OK" -ForegroundColor Green
        $successCount++
    } catch {
        Write-Host "FAILED" -ForegroundColor Red
        Write-Host "    Error: $($_.Exception.Message)" -ForegroundColor Yellow
        $failCount++
    }
}

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host " Download Complete!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Results: $successCount successful, $failCount failed" -ForegroundColor $(if ($failCount -eq 0) { "Green" } else { "Yellow" })
Write-Host ""
Write-Host "NEXT STEPS:" -ForegroundColor Yellow
Write-Host ""
Write-Host "1. Initialize Flutter project structure:" -ForegroundColor White
Write-Host "   flutter create . --platforms=android,ios" -ForegroundColor Cyan
Write-Host ""
Write-Host "2. Install dependencies:" -ForegroundColor White
Write-Host "   flutter pub get" -ForegroundColor Cyan
Write-Host ""
Write-Host "3. Run the app:" -ForegroundColor White
Write-Host "   flutter run" -ForegroundColor Cyan
Write-Host ""
Write-Host "TEST CREDENTIALS:" -ForegroundColor Yellow
Write-Host "  Phone: 0984664723" -ForegroundColor White
Write-Host "  PIN: 7575" -ForegroundColor White
Write-Host ""
Write-Host "BACKEND URL:" -ForegroundColor Yellow
Write-Host "  https://smartpay-utility.preview.emergentagent.com/api" -ForegroundColor White
Write-Host ""
