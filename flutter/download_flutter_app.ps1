# SmartPay Utility - Flutter App Download Script
# IMPORTANT: Run this from a normal directory (NOT System32)
# Example: cd C:\Users\YourName\Documents then run this script
#
# OFFLINE MODE: The app is configured with offlineMode = true
# This allows testing without connecting to the backend server
# Demo credentials: Phone: 0999123456, PIN: 1234

$baseUrl = "https://smartpay-utility.preview.emergentagent.com/api/flutter"
$projectName = "smartpay_utility"

# Check if running from System32 and warn user
if ($PWD.Path -like "*System32*") {
    Write-Host "WARNING: You are running from System32. Please change to a different directory!" -ForegroundColor Red
    Write-Host "Run these commands first:" -ForegroundColor Yellow
    Write-Host "  cd ~\Documents" -ForegroundColor Cyan
    Write-Host "  # Then run this script again" -ForegroundColor Cyan
    Write-Host ""
    $response = Read-Host "Do you want to continue anyway in your Documents folder? (y/n)"
    if ($response -eq 'y') {
        Set-Location "$env:USERPROFILE\Documents"
        Write-Host "Changed to: $PWD" -ForegroundColor Green
    } else {
        exit
    }
}

Write-Host "Working directory: $PWD" -ForegroundColor Cyan
Write-Host ""

# Create project structure with full paths
$basePath = Join-Path $PWD $projectName
$folders = @(
    $basePath,
    (Join-Path $basePath "lib"),
    (Join-Path $basePath "lib\models"),
    (Join-Path $basePath "lib\providers"),
    (Join-Path $basePath "lib\screens"),
    (Join-Path $basePath "lib\services"),
    (Join-Path $basePath "lib\utils"),
    (Join-Path $basePath "lib\widgets")
)

Write-Host "Creating directories..." -ForegroundColor Yellow
foreach ($folder in $folders) {
    if (!(Test-Path $folder)) {
        New-Item -ItemType Directory -Force -Path $folder | Out-Null
        Write-Host "  Created: $folder" -ForegroundColor Gray
    }
}

Write-Host ""
Write-Host "Downloading SmartPay Utility Flutter App..." -ForegroundColor Cyan
Write-Host ""

# Helper function to download files
function Download-File {
    param (
        [string]$url,
        [string]$outFile
    )
    try {
        Invoke-WebRequest -Uri $url -OutFile $outFile -ErrorAction Stop
        Write-Host "  OK: $outFile" -ForegroundColor Green
        return $true
    } catch {
        Write-Host "  FAILED: $outFile - $($_.Exception.Message)" -ForegroundColor Red
        return $false
    }
}

# Download root files
Write-Host "[1/7] Root files..." -ForegroundColor Yellow
Download-File "$baseUrl/pubspec.yaml" (Join-Path $basePath "pubspec.yaml")
Download-File "$baseUrl/README.md" (Join-Path $basePath "README.md")

# Download main entry
Write-Host "[2/7] Main entry..." -ForegroundColor Yellow
Download-File "$baseUrl/lib/main.dart" (Join-Path $basePath "lib\main.dart")

# Download models
Write-Host "[3/7] Models..." -ForegroundColor Yellow
Download-File "$baseUrl/lib/models/models.dart" (Join-Path $basePath "lib\models\models.dart")

# Download providers
Write-Host "[4/7] Providers..." -ForegroundColor Yellow
Download-File "$baseUrl/lib/providers/auth_provider.dart" (Join-Path $basePath "lib\providers\auth_provider.dart")
Download-File "$baseUrl/lib/providers/theme_provider.dart" (Join-Path $basePath "lib\providers\theme_provider.dart")

# Download screens
Write-Host "[5/7] Screens (15 files)..." -ForegroundColor Yellow
$screens = @(
    "buy_token_screen.dart",
    "forgot_pin_screen.dart",
    "history_tab.dart",
    "home_tab.dart",
    "login_screen.dart",
    "main_screen.dart",
    "monitoring_tab.dart",
    "organization_tab.dart",
    "payment_screen.dart",
    "profile_tab.dart",
    "register_screen.dart",
    "services_tab.dart",
    "smart_assistant_tab.dart",
    "splash_screen.dart",
    "subscriptions_tab.dart"
)

foreach ($screen in $screens) {
    Download-File "$baseUrl/lib/screens/$screen" (Join-Path $basePath "lib\screens\$screen")
}

# Download services
Write-Host "[6/7] Services..." -ForegroundColor Yellow
$services = @("api_service.dart", "biometric_service.dart", "location_service.dart")
foreach ($service in $services) {
    Download-File "$baseUrl/lib/services/$service" (Join-Path $basePath "lib\services\$service")
}

# Download utils and widgets
Write-Host "[7/7] Utils & Widgets..." -ForegroundColor Yellow
Download-File "$baseUrl/lib/utils/theme.dart" (Join-Path $basePath "lib\utils\theme.dart")
Download-File "$baseUrl/lib/widgets/countdown_timer.dart" (Join-Path $basePath "lib\widgets\countdown_timer.dart")

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Download Complete!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Project location: $basePath" -ForegroundColor Yellow
Write-Host ""
Write-Host "OFFLINE MODE ENABLED" -ForegroundColor Magenta
Write-Host "Demo credentials:" -ForegroundColor Yellow
Write-Host "  Phone: 0999123456" -ForegroundColor White
Write-Host "  PIN: 1234" -ForegroundColor White
Write-Host "  OTP: 123456 (for registration)" -ForegroundColor White
Write-Host ""
Write-Host "Next steps:" -ForegroundColor Yellow
Write-Host "  1. cd $projectName" -ForegroundColor White
Write-Host "  2. flutter create ." -ForegroundColor White
Write-Host "  3. flutter pub get" -ForegroundColor White
Write-Host "  4. flutter run" -ForegroundColor White
Write-Host ""
Write-Host "To switch to ONLINE mode later:" -ForegroundColor Cyan
Write-Host "  Edit lib/services/api_service.dart" -ForegroundColor White
Write-Host "  Set: static const bool offlineMode = false;" -ForegroundColor White
Write-Host ""
Write-Host "Features included:" -ForegroundColor Cyan
Write-Host "  - Real-time Meter Monitoring" -ForegroundColor White
Write-Host "  - Organization Cheque Payments" -ForegroundColor White
Write-Host "  - Smart Automation & AI Insights" -ForegroundColor White
Write-Host "  - Biometric Authentication" -ForegroundColor White
Write-Host "  - Location Tagging" -ForegroundColor White
Write-Host "  - OFFLINE Demo Mode" -ForegroundColor Magenta
