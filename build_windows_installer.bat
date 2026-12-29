@echo off
setlocal
title Build Spotify Windows Installer
echo ========================================================
echo   Building Spotify Windows Installer (SpotifySetup.exe)
echo ========================================================
echo.

set "PATH=%PATH%;D:\RSET\PROJECT\flutter\bin"
cd /d "%~dp0"

if not exist "server_config.json" (
    echo [ERROR] server_config.json is missing. Copy server_config.json.example and fill in the server key.
    pause
    exit /b 1
)

rem Always built again, so the installer never contains an old version of the app
echo Building the app...
call flutter build windows --release --dart-define-from-file=server_config.json
if errorlevel 1 (
    echo [ERROR] Flutter Windows release build failed.
    pause
    exit /b 1
)

if not exist "dist" mkdir "dist"

set "MAKENSIS=C:\Program Files (x86)\NSIS\makensis.exe"
if not exist "%MAKENSIS%" set "MAKENSIS=C:\Program Files\NSIS\makensis.exe"
if not exist "%MAKENSIS%" (
    echo [ERROR] NSIS makensis.exe not found. Please install NSIS.
    pause
    exit /b 1
)

echo Compiling NSIS installer...
"%MAKENSIS%" "installer\SpotifySetup.nsi"

if %ERRORLEVEL% EQU 0 (
    echo.
    echo ========================================================
    echo   INSTALLER BUILD SUCCESSFUL!
    echo   Shareable installer located at:
    echo   %~dp0dist\SpotifySetup.exe
    echo ========================================================
) else (
    echo.
    echo ========================================================
    echo   INSTALLER BUILD FAILED.
    echo ========================================================
)
pause
