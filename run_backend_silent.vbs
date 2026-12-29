Set WshShell = CreateObject("WScript.Shell")
Dim fso, scriptDir, domainFile, domain
Set fso = CreateObject("Scripting.FileSystemObject")
scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)

' Starts the song server of the Android project when it's next to this folder. It's newer and both apps use it.
Dim androidServer
androidServer = fso.GetParentFolderName(scriptDir) & "\Spotify_Native_Android\run_backend_silent.vbs"
If fso.FileExists(androidServer) Then
    WshShell.Run "wscript.exe """ & androidServer & """", 0, False
    WScript.Quit
End If

domain = "removal-magnolia-overhand.ngrok-free.dev"
domainFile = scriptDir & "\ngrok_domain.txt"
If fso.FileExists(domainFile) Then
    Dim txt
    Set txt = fso.OpenTextFile(domainFile, 1)
    domain = Trim(txt.ReadLine)
    txt.Close
End If

' 1. Start Python backend silently
WshShell.CurrentDirectory = scriptDir & "\cloud_functions"
WshShell.Run "cmd /c python main.py", 0, False

' 2. Wait 2 seconds and launch Ngrok tunnel silently
WScript.Sleep 2000
WshShell.Run "cmd /c ngrok http --domain=" & domain & " 8080", 0, False

Set WshShell = Nothing
Set fso = Nothing
