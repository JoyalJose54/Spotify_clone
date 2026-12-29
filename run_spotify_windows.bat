@echo off
setlocal
title Spotify for Windows
echo ========================================================
echo   Launching Spotify for Windows
echo ========================================================
echo.

set "PATH=%PATH%;D:\RSET\PROJECT\flutter\bin"

cd /d "%~dp0"

set "RELEASE_EXE=%~dp0build\windows\x64\runner\Release\Spotify.exe"
set "DEBUG_EXE=%~dp0build\windows\x64\runner\Debug\Spotify.exe"

if exist "%RELEASE_EXE%" (
    echo Starting Spotify [Release]...
    start "" "%RELEASE_EXE%"
    goto done
)

if exist "%DEBUG_EXE%" (
    echo Starting Spotify [Debug]...
    start "" "%DEBUG_EXE%"
    goto done
)

echo No pre-built Spotify binary found.
echo Launching with Flutter...
flutter run -d windows --dart-define-from-file=server_config.json

:done
echo Spotify is running.
