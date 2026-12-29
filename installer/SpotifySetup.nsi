; Spotify Windows Installer Script (NSIS + MUI2)
; Produces a shareable Windows setup .exe with Start Menu, Desktop, and Add/Remove Programs uninstaller.

Unicode True

!include "MUI2.nsh"
!include "FileFunc.nsh"
!include "x64.nsh"

; -----------------------------------------------------------------------------
; Application Metadata
; -----------------------------------------------------------------------------
!define APP_NAME        "Spotify"
; Not made by Spotify, so the publisher must not say that
!define APP_PUBLISHER   "Joyal Jose"
!define APP_VERSION     "1.1.0"
!define APP_VERSION_NUM "1.1.0.0"
!define APP_EXE         "Spotify.exe"
!define UNINST_KEY      "Software\Microsoft\Windows\CurrentVersion\Uninstall\Spotify"
!define APP_REG_KEY     "Software\SpotifyClone"

!define RELEASE_DIR     "..\build\windows\x64\runner\Release"
!define ICON_PATH       "..\windows\runner\resources\app_icon.ico"
!define CRT_DIR         "C:\Program Files\Microsoft Visual Studio\18\Community\VC\Redist\MSVC\14.51.36231\x64\Microsoft.VC145.CRT"

Name "${APP_NAME}"
; build_windows_installer.bat gives the name, see there
!ifndef OUT_NAME
  !define OUT_NAME "SpotifySetup-Private.exe"
!endif
OutFile "..\dist\${OUT_NAME}"
InstallDir "$PROGRAMFILES64\Spotify"
InstallDirRegKey HKLM "${APP_REG_KEY}" "Install_Dir"
RequestExecutionLevel admin
SetCompressor /SOLID lzma
ShowInstDetails show
ShowUninstDetails show

; Version info embedded in SpotifySetup.exe
VIProductVersion "${APP_VERSION_NUM}"
VIAddVersionKey "ProductName"      "${APP_NAME} Installer"
VIAddVersionKey "CompanyName"      "${APP_PUBLISHER}"
VIAddVersionKey "FileDescription"  "${APP_NAME} Windows Setup"
VIAddVersionKey "FileVersion"      "${APP_VERSION_NUM}"
VIAddVersionKey "ProductVersion"   "${APP_VERSION_NUM}"
VIAddVersionKey "LegalCopyright"   "Copyright (C) 2026 ${APP_PUBLISHER}"

; -----------------------------------------------------------------------------
; Modern UI Configuration
; -----------------------------------------------------------------------------
!define MUI_ABORTWARNING
!define MUI_ICON "${ICON_PATH}"
!define MUI_UNICON "${ICON_PATH}"
!define MUI_FINISHPAGE_RUN "$INSTDIR\${APP_EXE}"
!define MUI_FINISHPAGE_RUN_TEXT "Launch ${APP_NAME}"

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_COMPONENTS
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_UNPAGE_FINISH

!insertmacro MUI_LANGUAGE "English"

; -----------------------------------------------------------------------------
; Helper Functions
; -----------------------------------------------------------------------------
Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_OK|MB_ICONSTOP "${APP_NAME} requires a 64-bit version of Windows."
    Abort
  ${EndIf}
  SetRegView 64
  SetShellVarContext all
FunctionEnd

Function un.onInit
  SetRegView 64
  SetShellVarContext all
FunctionEnd

; -----------------------------------------------------------------------------
; Install Sections
; -----------------------------------------------------------------------------
Section "${APP_NAME} Application (required)" SecApp
  SectionIn RO

  ; Stop running instance so files are not locked during upgrade/reinstall
  nsExec::ExecToStack 'taskkill /F /IM "${APP_EXE}"'
  Pop $0
  Pop $1
  Sleep 300

  SetOutPath "$INSTDIR"

  ; Core executable and runtime DLLs (excludes .lib/.exp build artifacts)
  File "${RELEASE_DIR}\${APP_EXE}"
  File "${RELEASE_DIR}\*.dll"

  ; App-local MSVC x64 CRT DLLs so the app runs even on fresh Windows installs
  File /nonfatal "${CRT_DIR}\*.dll"

  ; Flutter assets, AOT snapshot, and ICU data
  SetOutPath "$INSTDIR\data"
  File /r "${RELEASE_DIR}\data\*.*"

  SetOutPath "$INSTDIR"

  ; Write uninstaller and registry entries for Windows Settings -> Installed Apps
  WriteUninstaller "$INSTDIR\Uninstall.exe"

  WriteRegStr HKLM "${APP_REG_KEY}" "Install_Dir" "$INSTDIR"

  WriteRegStr HKLM "${UNINST_KEY}" "DisplayName" "${APP_NAME}"
  WriteRegStr HKLM "${UNINST_KEY}" "DisplayVersion" "${APP_VERSION}"
  WriteRegStr HKLM "${UNINST_KEY}" "Publisher" "${APP_PUBLISHER}"
  WriteRegStr HKLM "${UNINST_KEY}" "DisplayIcon" "$INSTDIR\${APP_EXE},0"
  WriteRegStr HKLM "${UNINST_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKLM "${UNINST_KEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKLM "${UNINST_KEY}" "QuietUninstallString" '"$INSTDIR\Uninstall.exe" /S'
  WriteRegDWORD HKLM "${UNINST_KEY}" "NoModify" 1
  WriteRegDWORD HKLM "${UNINST_KEY}" "NoRepair" 1

  ${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
  IntFmt $0 "0x%08X" $0
  WriteRegDWORD HKLM "${UNINST_KEY}" "EstimatedSize" "$0"
SectionEnd

Section "Start Menu Shortcuts" SecStartMenu
  SetOutPath "$INSTDIR"
  CreateDirectory "$SMPROGRAMS\${APP_NAME}"
  CreateShortCut "$SMPROGRAMS\${APP_NAME}\${APP_NAME}.lnk" "$INSTDIR\${APP_EXE}" "" "$INSTDIR\${APP_EXE}" 0
  CreateShortCut "$SMPROGRAMS\${APP_NAME}\Uninstall ${APP_NAME}.lnk" "$INSTDIR\Uninstall.exe" "" "$INSTDIR\Uninstall.exe" 0
SectionEnd

Section "Desktop Shortcut" SecDesktop
  SetOutPath "$INSTDIR"
  CreateShortCut "$DESKTOP\${APP_NAME}.lnk" "$INSTDIR\${APP_EXE}" "" "$INSTDIR\${APP_EXE}" 0
SectionEnd

!insertmacro MUI_FUNCTION_DESCRIPTION_BEGIN
  !insertmacro MUI_DESCRIPTION_TEXT ${SecApp} "Install ${APP_NAME} desktop application files and audio engine."
  !insertmacro MUI_DESCRIPTION_TEXT ${SecStartMenu} "Add ${APP_NAME} and Uninstall shortcuts to the Windows Start Menu."
  !insertmacro MUI_DESCRIPTION_TEXT ${SecDesktop} "Create a ${APP_NAME} shortcut on your Desktop."
!insertmacro MUI_FUNCTION_DESCRIPTION_END

; -----------------------------------------------------------------------------
; Uninstaller Section
; -----------------------------------------------------------------------------
Section "Uninstall"
  ; Close app if currently running
  nsExec::ExecToStack 'taskkill /F /IM "${APP_EXE}"'
  Pop $0
  Pop $1
  Sleep 300

  ; Remove shortcuts
  Delete "$DESKTOP\${APP_NAME}.lnk"
  Delete "$SMPROGRAMS\${APP_NAME}\${APP_NAME}.lnk"
  Delete "$SMPROGRAMS\${APP_NAME}\Uninstall ${APP_NAME}.lnk"
  RMDir "$SMPROGRAMS\${APP_NAME}"

  ; Remove installed files & folder
  RMDir /r "$INSTDIR\data"
  Delete "$INSTDIR\${APP_EXE}"
  Delete "$INSTDIR\*.dll"
  Delete "$INSTDIR\Uninstall.exe"
  ; Without /r, so nothing else in a folder the user chose is deleted
  RMDir "$INSTDIR"

  ; Remove registry entries
  DeleteRegKey HKLM "${UNINST_KEY}"
  DeleteRegKey HKLM "${APP_REG_KEY}"
SectionEnd
