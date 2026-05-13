@echo off
REM My Utilities Flutter App - Windows Download Script
REM This script downloads the complete Flutter app source code

SET OUTPUT_DIR=my_utilities_app
SET API_URL=https://smartpay-utility.preview.emergentagent.com

echo ============================================
echo    My Utilities - Flutter App Downloader
echo ============================================
echo.

REM Check if PowerShell is available
where powershell >nul 2>nul
if %ERRORLEVEL% NEQ 0 (
    echo PowerShell not found. Please install PowerShell or use the manual download.
    pause
    exit /b 1
)

REM Run PowerShell script
powershell -ExecutionPolicy Bypass -File "%~dp0download_app.ps1" -OutputDir "%OUTPUT_DIR%" -ApiUrl "%API_URL%"

pause
