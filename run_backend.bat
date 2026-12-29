@echo off
rem Starts the locked song server of the Android project, which both apps use.
rem The copy in this folder has no key check, so it must not be opened to the internet.
set "SERVER=%~dp0..\Spotify_Native_Android\run_ngrok_backend.bat"
if not exist "%SERVER%" (
    echo The Android project was not found next to this folder.
    pause
    exit /b 1
)
call "%SERVER%"
