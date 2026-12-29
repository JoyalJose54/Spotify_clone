' Starts the locked song server of the Android project, which both apps use.
' The copy in this folder has no key check, so it must not be opened to the internet.
Set fso = CreateObject("Scripting.FileSystemObject")
projects = fso.GetParentFolderName(fso.GetParentFolderName(WScript.ScriptFullName))
server = projects & "\Spotify_Native_Android\run_backend_silent.vbs"
If fso.FileExists(server) Then
    CreateObject("WScript.Shell").Run "wscript.exe """ & server & """", 0, False
Else
    MsgBox "The Android project was not found next to this folder.", 48, "Song server"
End If
