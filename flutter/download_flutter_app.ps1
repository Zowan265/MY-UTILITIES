# SmartPay Utility - Flutter App Download Script
# Run this in PowerShell from your desired project directory

$baseUrl = "https://smartpay-utility.preview.emergentagent.com/api/flutter"
$projectName = "smartpay_utility"

# Create project structure
$folders = @(
    "$projectName",
    "$projectName/lib",
    "$projectName/lib/models",
    "$projectName/lib/providers",
    "$projectName/lib/screens",
    "$projectName/lib/services",
    "$projectName/lib/utils",
    "$projectName/lib/widgets"
)

foreach ($folder in $folders) {
    New-Item -ItemType Directory -Force -Path $folder | Out-Null
}

Write-Host "Downloading SmartPay Utility Flutter App..." -ForegroundColor Cyan

# Root files
Invoke-WebRequest -Uri "$baseUrl/pubspec.yaml" -OutFile "$projectName/pubspec.yaml"
Write-Host "Downloaded: pubspec.yaml" -ForegroundColor Green

Invoke-WebRequest -Uri "$baseUrl/README.md" -OutFile "$projectName/README.md"
Write-Host "Downloaded: README.md" -ForegroundColor Green

# Main entry
Invoke-WebRequest -Uri "$baseUrl/lib/main.dart" -OutFile "$projectName/lib/main.dart"
Write-Host "Downloaded: lib/main.dart" -ForegroundColor Green

# Models
Invoke-WebRequest -Uri "$baseUrl/lib/models/models.dart" -OutFile "$projectName/lib/models/models.dart"
Write-Host "Downloaded: lib/models/models.dart" -ForegroundColor Green

# Providers
Invoke-WebRequest -Uri "$baseUrl/lib/providers/auth_provider.dart" -OutFile "$projectName/lib/providers/auth_provider.dart"
Write-Host "Downloaded: lib/providers/auth_provider.dart" -ForegroundColor Green

Invoke-WebRequest -Uri "$baseUrl/lib/providers/theme_provider.dart" -OutFile "$projectName/lib/providers/theme_provider.dart"
Write-Host "Downloaded: lib/providers/theme_provider.dart" -ForegroundColor Green

# Screens (All 14 screens)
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
    Invoke-WebRequest -Uri "$baseUrl/lib/screens/$screen" -OutFile "$projectName/lib/screens/$screen"
    Write-Host "Downloaded: lib/screens/$screen" -ForegroundColor Green
}

# Services
$services = @(
    "api_service.dart",
    "biometric_service.dart",
    "location_service.dart"
)

foreach ($service in $services) {
    Invoke-WebRequest -Uri "$baseUrl/lib/services/$service" -OutFile "$projectName/lib/services/$service"
    Write-Host "Downloaded: lib/services/$service" -ForegroundColor Green
}

# Utils
Invoke-WebRequest -Uri "$baseUrl/lib/utils/theme.dart" -OutFile "$projectName/lib/utils/theme.dart"
Write-Host "Downloaded: lib/utils/theme.dart" -ForegroundColor Green

# Widgets
Invoke-WebRequest -Uri "$baseUrl/lib/widgets/countdown_timer.dart" -OutFile "$projectName/lib/widgets/countdown_timer.dart"
Write-Host "Downloaded: lib/widgets/countdown_timer.dart" -ForegroundColor Green

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Download Complete!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Next steps:" -ForegroundColor Yellow
Write-Host "1. cd $projectName" -ForegroundColor White
Write-Host "2. flutter pub get" -ForegroundColor White
Write-Host "3. flutter run" -ForegroundColor White
Write-Host ""
Write-Host "New features included:" -ForegroundColor Cyan
Write-Host "  - Real-time Meter Monitoring (monitoring_tab.dart)" -ForegroundColor White
Write-Host "  - Organization Cheque Payments (organization_tab.dart)" -ForegroundColor White
Write-Host "  - Smart Automation & AI Insights (smart_assistant_tab.dart)" -ForegroundColor White
