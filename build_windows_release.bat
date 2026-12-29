@echo off
title Build Spotify for Windows (Release)
echo ========================================================
echo   Building Spotify for Windows (Production Release)
echo ========================================================
echo.

set "PATH=%PATH%;D:\RSET\PROJECT\flutter\bin"

cd /d "%~dp0"

echo Running flutter build windows --release...
call flutter build windows --release --dart-define-from-file=server_config.json

if %ERRORLEVEL% EQU 0 (
    echo.
    echo ========================================================
    echo   BUILD SUCCESSFUL!
    echo   Executable located at:
    echo   %~dp0build\windows\x64\runner\Release\Spotify.exe
    echo ========================================================
) else (
    echo.
    echo ========================================================
    echo   BUILD FAILED. Please inspect the errors above.
    echo ========================================================
)

pause
