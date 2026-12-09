# Creates the desktop shortcut for Play-SouthernCross.ps1.
$Here = Split-Path -Parent $MyInvocation.MyCommand.Definition
$desktop = [Environment]::GetFolderPath('Desktop')
$link = Join-Path $desktop 'Южный крест — запуск Arma.lnk'
$shell = New-Object -ComObject WScript.Shell
# WScript.Shell cannot save a non-ANSI file name on this system: save under a plain name, then rename.
$tmp = Join-Path $desktop 'SouthernCross-Arma.lnk'
$s = $shell.CreateShortcut($tmp)
$s.TargetPath = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$s.Arguments = '-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + (Join-Path $Here 'Play-SouthernCross.ps1') + '"'
$s.WorkingDirectory = $Here
$s.IconLocation = 'H:\SteamLibrary\steamapps\common\Arma 3\arma3_x64.exe,0'
$s.Description = 'Arma 3 с модами и настройками для «Южного креста» (без BattlEye, с хабом BlackFox)'
$s.Save()
if (Test-Path -LiteralPath $link) { Remove-Item -LiteralPath $link -Force }
Rename-Item -LiteralPath $tmp -NewName (Split-Path -Leaf $link)
Write-Output $link
