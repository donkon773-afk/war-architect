# Starts Arma 3 itself (no mission is forced) with everything "Southern Cross" needs:
# the same 106 mods and parameters as your last real session, BattlEye off (the bridge extension
# needs that), Steam and the BlackFox hub running. Errors are shown in a message box.
# Mod list:   southern-cross-mods.txt  (one folder per line; refresh with: node tools\make-southern-cross-launch.js)
# Parameters: southern-cross-args.txt  (one per line)
param([switch]$Check)          # -Check: validate everything and print the result without starting the game
$ErrorActionPreference = 'Stop'
$Here = Split-Path -Parent $MyInvocation.MyCommand.Definition
$Game = 'H:\SteamLibrary\steamapps\common\Arma 3'
$Exe  = Join-Path $Game 'arma3_x64.exe'
$Hub  = Join-Path $env:USERPROFILE 'Desktop\BlackFoxGroup AI'
$notes = New-Object System.Collections.Generic.List[string]

function Stop-WithMessage($text) {
  if ($Check) { Write-Output ("FAIL: " + $text); exit 1 }
  Add-Type -AssemblyName System.Windows.Forms
  [void][System.Windows.Forms.MessageBox]::Show($text, 'Южный крест — запуск', 'OK', 'Warning')
  exit 1
}

try {
  if (-not (Test-Path -LiteralPath $Exe)) { Stop-WithMessage "Не найдена игра: $Exe" }
  if (Get-Process -Name 'arma3_x64' -ErrorAction SilentlyContinue) { Stop-WithMessage 'Arma 3 уже запущена. Закройте её и повторите.' }

  # --- queued update: files placed in launch\pending are installed now, while the game is certainly closed
  $pending = Join-Path $Here 'pending'
  $queued = @()
  if (Test-Path -LiteralPath $pending) { $queued = @(Get-ChildItem -LiteralPath $pending -Recurse -File -Filter *.pbo) }
  if ($queued.Count -and -not $Check) {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $keep = Join-Path (Split-Path -Parent $Here) ("backups\launcher-update-" + $stamp)
    foreach ($f in $queued) {
      $dest = if ($f.Directory.Name -eq 'missions') { Join-Path $Game ("MPMissions\\" + $f.Name) } else { Join-Path $Game ("@NeroAI_Operations_Test_20261014\addons\\" + $f.Name) }
      if (Test-Path -LiteralPath $dest) { New-Item -ItemType Directory -Force -Path (Join-Path $keep $f.Directory.Name) | Out-Null; Copy-Item -LiteralPath $dest -Destination (Join-Path $keep ($f.Directory.Name + "\\" + $f.Name)) -Force }
      Copy-Item -LiteralPath $f.FullName -Destination $dest -Force
      if ((Get-FileHash -LiteralPath $f.FullName).Hash -ne (Get-FileHash -LiteralPath $dest).Hash) { Stop-WithMessage ("Не удалось установить обновление: " + $f.Name) }
    }
    Rename-Item -LiteralPath $pending -NewName ("applied-" + $stamp)
  }
  if ($queued.Count -and $Check) { $notes.Add(("В очереди обновление: {0} файлов (установится при обычном запуске)" -f $queued.Count)) }

  # --- mods: every folder must exist; our local mod must be in the list and complete
  $mods = @(Get-Content -LiteralPath (Join-Path $Here 'southern-cross-mods.txt') -Encoding UTF8 | Where-Object { $_.Trim() })
  $missing = @($mods | Where-Object { -not (Test-Path -LiteralPath $_) })
  if ($missing.Count) { Stop-WithMessage ("Не найдены папки модов:`n" + ($missing -join "`n")) }
  $local = Join-Path $Game '@NeroAI_Operations_Test_20261014'
  if ($mods -notcontains $local) { $mods += $local }
  $need = 'BFBridge_x64.dll', 'addons\blackfox_bridge.pbo', 'addons\acw_sensors.pbo', 'addons\acw_guidance.pbo', 'addons\acw_guidance_patches.pbo', 'addons\acw_pook_airdefense.pbo'
  $lost = @($need | Where-Object { -not (Test-Path -LiteralPath (Join-Path $local $_)) })
  if ($lost.Count) { Stop-WithMessage ("В моде $local не хватает файлов:`n" + ($lost -join "`n")) }
  # a second copy of the same addons must not be loaded together with the first
  $mods = @($mods | Where-Object { $_ -notmatch '\\@BlackFoxBridge$' -and $_ -notmatch '\\@ACW_Guidance$' })

  # --- Steam: the game needs a running client
  if (-not (Get-Process -Name 'steam' -ErrorAction SilentlyContinue)) {
    if ($Check) { $notes.Add('Steam не запущен (при обычном запуске будет запущен)') } else {
      Start-Process 'steam://open/main'
      for ($i = 0; $i -lt 60 -and -not (Get-Process -Name 'steam' -ErrorAction SilentlyContinue); $i++) { Start-Sleep -Seconds 1 }
      Start-Sleep -Seconds 8
    }
  }

  # --- BlackFox hub: start it quietly if it is not listening (the game also works without it, just without the models)
  $hubUp = [bool](Get-NetTCPConnection -LocalPort 8765 -State Listen -ErrorAction SilentlyContinue)
  if (-not $hubUp) {
    if ($Check) { $notes.Add('Хаб BlackFox не запущен (при обычном запуске будет запущен)') }
    elseif (Test-Path -LiteralPath (Join-Path $Hub 'hub_server.py')) {
      $py = @("$env:LOCALAPPDATA\Programs\Python\Python312\python.exe", (Get-Command python.exe -ErrorAction SilentlyContinue).Source) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
      if ($py) {
        $si = ([wmiclass]'Win32_ProcessStartup').CreateInstance(); $si.ShowWindow = 0
        $cmd = "cmd.exe /c `"`"$py`" -u `"$Hub\hub_server.py`" 8765 >> `"$Hub\data\hub.log`" 2>&1`""
        [void]([wmiclass]'Win32_Process').Create($cmd, $Hub, $si)
      }
    }
  }

  # --- parameter file: one argument per line (the mod list is far too long for a shortcut)
  $params = @(Get-Content -LiteralPath (Join-Path $Here 'southern-cross-args.txt') -Encoding UTF8 | Where-Object { $_.Trim() })
  $params += '-mod=' + ($mods -join ';')
  $par = Join-Path $Here 'southern-cross.par'
  [System.IO.File]::WriteAllLines($par, $params, (New-Object System.Text.UTF8Encoding($false)))

  $missions = 'Australia_CivilWar_2035_Ops30.australia.pbo', 'Australia_CivilWar_2035_Frontline.australia.pbo' | Where-Object { Test-Path -LiteralPath (Join-Path $Game "MPMissions\$_") }
  if ($Check) {
    Write-Output ("OK: модов {0}, параметры: {1}, сценарии: {2}, хаб: {3}" -f $mods.Count, (($params | Where-Object { $_ -notlike '-mod=*' }) -join ' '), ($missions -join ', '), $(if ($hubUp) { 'работает' } else { 'не запущен' }))
    $notes | ForEach-Object { Write-Output ("NOTE: " + $_) }
    exit 0
  }
  # Starting the game executable directly (not the launcher) keeps BattlEye off.
  # The arguments go on the command line, exactly as the official launcher passes them. A plain-text -par file is
  # read by the game as a config ("'-' encountered instead of '='") and the game quits at once; the .par file above
  # is kept only as a readable record of what was used.
  $line = ($params | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' '
  if ($line.Length -gt 30000) { Stop-WithMessage ("Слишком длинная строка запуска: {0} символов (предел Windows 32767). Сократите список модов." -f $line.Length) }
  $started = Start-Process -FilePath $Exe -ArgumentList $line -WorkingDirectory $Game -PassThru
  # The game reports a bad start within seconds; tell the user instead of failing silently.
  Start-Sleep -Seconds 12
  $started.Refresh()
  if ($started.HasExited) {
    $rpt = Get-ChildItem -LiteralPath (Join-Path $env:LOCALAPPDATA 'Arma 3') -Filter *.rpt | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    $why = if ($rpt) { (Select-String -LiteralPath $rpt.FullName -Pattern 'ErrorMessage: (.*)' | Select-Object -First 1 | ForEach-Object { $_.Matches[0].Groups[1].Value }) } else { '' }
    Stop-WithMessage ("Игра закрылась сразу после запуска.`n" + $(if ($why) { $why } else { 'Причина в журнале: ' + $(if ($rpt) { $rpt.FullName } else { 'журнал не найден' }) }))
  }
} catch {
  Stop-WithMessage ("Ошибка запуска: " + $_.Exception.Message)
}
