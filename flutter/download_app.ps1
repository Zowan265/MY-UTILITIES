# My Utilities Flutter App - PowerShell Download Script
# This script downloads the complete Flutter app source code

param(
    [string]$OutputDir = ".\my_utilities_app",
    [string]$ApiUrl = "https://smartpay-utility.preview.emergentagent.com"
)

$ErrorActionPreference = "Stop"

Write-Host "============================================" -ForegroundColor Cyan
Write-Host "   My Utilities - Flutter App Downloader   " -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan
Write-Host ""

# Create output directory
if (Test-Path $OutputDir) {
    Write-Host "Directory '$OutputDir' already exists. Removing..." -ForegroundColor Yellow
    Remove-Item -Recurse -Force $OutputDir
}

New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
Write-Host "Created directory: $OutputDir" -ForegroundColor Green

# API endpoint for Flutter files
$baseUrl = "$ApiUrl/api/flutter"

Write-Host ""
Write-Host "Fetching file list from server..." -ForegroundColor Cyan

try {
    # Get list of all Flutter files
    $filesResponse = Invoke-RestMethod -Uri "$baseUrl-files" -Method GET -ContentType "application/json"
    $files = $filesResponse.files
    
    Write-Host "Found $($files.Count) files to download" -ForegroundColor Green
    Write-Host ""
    
    $downloadedCount = 0
    $failedCount = 0
    
    foreach ($file in $files) {
        $relativePath = $file.path
        $localPath = Join-Path $OutputDir $relativePath
        $localDir = Split-Path $localPath -Parent
        
        # Create directory if it doesn't exist
        if (-not (Test-Path $localDir)) {
            New-Item -ItemType Directory -Path $localDir -Force | Out-Null
        }
        
        try {
            # Download file content
            $fileUrl = "$baseUrl/$relativePath"
            $content = Invoke-RestMethod -Uri $fileUrl -Method GET
            
            # Handle different content types
            if ($relativePath -match "\.(png|jpg|jpeg|gif|ico)$") {
                # Binary file - download as bytes
                Invoke-WebRequest -Uri $fileUrl -OutFile $localPath
            } else {
                # Text file
                if ($content -is [string]) {
                    Set-Content -Path $localPath -Value $content -NoNewline
                } else {
                    $content | ConvertTo-Json -Depth 100 | Set-Content -Path $localPath -NoNewline
                }
            }
            
            $downloadedCount++
            Write-Host "  [OK] $relativePath" -ForegroundColor Green
        }
        catch {
            $failedCount++
            Write-Host "  [FAIL] $relativePath - $($_.Exception.Message)" -ForegroundColor Red
        }
    }
    
    Write-Host ""
    Write-Host "============================================" -ForegroundColor Cyan
    Write-Host "Download Complete!" -ForegroundColor Green
    Write-Host "  Downloaded: $downloadedCount files" -ForegroundColor Green
    if ($failedCount -gt 0) {
        Write-Host "  Failed: $failedCount files" -ForegroundColor Red
    }
    Write-Host "  Location: $((Resolve-Path $OutputDir).Path)" -ForegroundColor Cyan
    Write-Host "============================================" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "Next Steps:" -ForegroundColor Yellow
    Write-Host "  1. cd $OutputDir" -ForegroundColor White
    Write-Host "  2. flutter pub get" -ForegroundColor White
    Write-Host "  3. flutter run" -ForegroundColor White
    Write-Host ""
    Write-Host "To build release APK:" -ForegroundColor Yellow
    Write-Host "  flutter build apk --release" -ForegroundColor White
    Write-Host ""
    Write-Host "To build iOS (on macOS):" -ForegroundColor Yellow
    Write-Host "  flutter build ios --release" -ForegroundColor White
    Write-Host ""
}
catch {
    Write-Host ""
    Write-Host "Error: Failed to fetch file list from server" -ForegroundColor Red
    Write-Host $_.Exception.Message -ForegroundColor Red
    Write-Host ""
    Write-Host "Attempting alternative download method..." -ForegroundColor Yellow
    
    # Alternative: Download as ZIP if available
    try {
        $zipUrl = "$ApiUrl/api/flutter-download"
        $zipPath = Join-Path $OutputDir "flutter_app.zip"
        
        Write-Host "Downloading ZIP archive..." -ForegroundColor Cyan
        Invoke-WebRequest -Uri $zipUrl -OutFile $zipPath
        
        Write-Host "Extracting..." -ForegroundColor Cyan
        Expand-Archive -Path $zipPath -DestinationPath $OutputDir -Force
        Remove-Item $zipPath
        
        Write-Host "Download complete!" -ForegroundColor Green
    }
    catch {
        Write-Host ""
        Write-Host "Alternative download also failed." -ForegroundColor Red
        Write-Host "Please ensure the server is running and try again." -ForegroundColor Yellow
        exit 1
    }
}

# Update API URL in the downloaded files
Write-Host "Configuring API URL..." -ForegroundColor Cyan
$apiServicePath = Join-Path $OutputDir "lib\services\api_service.dart"
if (Test-Path $apiServicePath) {
    $content = Get-Content $apiServicePath -Raw
    $content = $content -replace 'static const String baseUrl = .*', "static const String baseUrl = '$ApiUrl/api';"
    Set-Content -Path $apiServicePath -Value $content
    Write-Host "API URL configured to: $ApiUrl" -ForegroundColor Green
}

Write-Host ""
Write-Host "Setup complete! Happy coding! 🚀" -ForegroundColor Cyan
