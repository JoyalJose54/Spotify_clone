@echo off
setlocal
title Build Spotify Windows Installers
rem Makes two installers in the dist folder:
rem   SpotifySetup.exe          to share. It has no server key, so it can't add songs unless a key is typed in the app
rem   SpotifySetup-Private.exe  for your own computers. It contains the server key, so never share it

set "PATH=%PATH%;D:\RSET\PROJECT\flutter\bin"
cd /d "%~dp0"

set "MAKENSIS=C:\Program Files (x86)\NSIS\makensis.exe"
if not exist "%MAKENSIS%" set "MAKENSIS=C:\Program Files\NSIS\makensis.exe"
if not exist "%MAKENSIS%" (
    echo [ERROR] NSIS makensis.exe not found. Please install NSIS.
    goto failed
)
if not exist "dist" mkdir "dist"

rem Always built again, so an installer never contains an old version of the app
echo [1/2] Building the installer to share...
call flutter build windows --release
if errorlevel 1 goto failed
"%MAKENSIS%" /V2 /DOUT_NAME=SpotifySetup.exe "installer\SpotifySetup.nsi"
if errorlevel 1 goto failed

if not exist "server_config.json" (
    echo There is no server_config.json, so the private installer is skipped.
    goto done
)

rem Last, so the app in the build folder is the one with the key
echo [2/2] Building your private installer...
call flutter build windows --release --dart-define-from-file=server_config.json
if errorlevel 1 goto failed
"%MAKENSIS%" /V2 /DOUT_NAME=SpotifySetup-Private.exe "installer\SpotifySetup.nsi"
if errorlevel 1 goto failed

:done
echo.
echo Finished. The installers are in %~dp0dist
pause
exit /b 0

:failed
echo.
echo [ERROR] The installer could not be built.
pause
exit /b 1
