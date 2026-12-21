@echo off
setlocal enabledelayedexpansion

REM ============================================
REM Silah - Rebuild & Run on Android Device
REM ============================================

REM --- Configuration ---
set "APP_DIR=%~dp0app"
set "DEVICE_ID=RZCY229PS6J"

REM --- Verify Flutter exists ---
where flutter >nul 2>&1
if errorlevel 1 (
    echo ERROR: Flutter is not installed or not in PATH.
    echo Please install Flutter or add it to your PATH.
    pause
    exit /b 1
)

REM --- Verify device is connected ---
echo Checking for device %DEVICE_ID%...
flutter devices | findstr "%DEVICE_ID%" >nul 2>&1
if errorlevel 1 (
    echo ERROR: Device %DEVICE_ID% not found.
    echo Please connect your Android device and enable USB debugging.
    echo Run "flutter devices" to see connected devices.
    pause
    exit /b 1
)

echo Device %DEVICE_ID% found.
echo Starting rebuild and run...

cd /d "%APP_DIR%"

REM --- Run the app on the device ---
flutter run -d "%DEVICE_ID%"

endlocal
