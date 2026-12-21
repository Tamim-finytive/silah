@echo off
setlocal enabledelayedexpansion

REM ============================================
REM Silah - Run Backend + Flutter App together
REM ============================================

REM --- Configuration ---
set "ROOT_DIR=%~dp0"
set "BACKEND_DIR=%ROOT_DIR%backend"
set "APP_DIR=%ROOT_DIR%app"
set "DEVICE_ID=RZCY229PS6J"
set "BACKEND_PORT=8281"

REM --- Verify Node is installed ---
where node >nul 2>&1
if errorlevel 1 (
    echo ERROR: Node.js is not installed or not in PATH.
    pause
    exit /b 1
)

REM --- Verify Flutter is installed ---
where flutter >nul 2>&1
if errorlevel 1 (
    echo ERROR: Flutter is not installed or not in PATH.
    pause
    exit /b 1
)

REM --- Verify backend dependencies are installed ---
if not exist "%BACKEND_DIR%\node_modules" (
    echo Installing backend dependencies...
    pushd "%BACKEND_DIR%"
    call npm install
    popd
)

REM --- Verify device is connected ---
echo Checking for device %DEVICE_ID%...
flutter devices | findstr "%DEVICE_ID%" >nul 2>&1
if errorlevel 1 (
    echo WARNING: Device %DEVICE_ID% not found. The app window will fail to start.
    echo Connect your Android device, enable USB debugging, and run "flutter devices".
)

echo.
echo Starting Silah Backend on port %BACKEND_PORT% ...
start "Silah Backend" /d "%BACKEND_DIR%" cmd /k "npm run start:dev"

REM --- Give the backend a moment to boot before launching the app ---
echo Waiting for backend to become ready...
timeout /t 8 /nobreak >nul

echo.
echo ============================================
echo  Backend : http://localhost:%BACKEND_PORT%/v1
echo  App     : launching on %DEVICE_ID%
echo ============================================
echo Close the two new windows to stop each service.
echo.
echo This window can be closed now.
timeout /t 5 /nobreak >nul
endlocal
