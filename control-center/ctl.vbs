' Silent launcher for ctl.ps1 (no console window flashes): wscript ctl.vbs start|stop|restart
Dim sh, fso, action, dir
Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
action = "start"
If WScript.Arguments.Count > 0 Then action = WScript.Arguments(0)
If action <> "start" And action <> "stop" And action <> "restart" Then action = "start"
dir = fso.GetParentFolderName(WScript.ScriptFullName)
sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & dir & "\ctl.ps1"" " & action, 0, False
