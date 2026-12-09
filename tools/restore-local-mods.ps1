# Возвращает локальные моды (@NeroAI_Operations_Test_20261014, @BlackFoxBridge, @Arma3MCP_Dev и др.) в папку игры
# из резервной копии, сделанной 2026-12-09 перед переустановкой Arma 3.
# Без -Apply только показывает, что будет скопировано. С -Apply копирует, не перезаписывая то, что уже есть в папке игры.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\restore-local-mods.ps1
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\restore-local-mods.ps1 -Apply
param(
  [switch]$Apply,
  [string]$Backup = 'G:\Documents\Arma 3 — резервная копия (2026-12-09)\Папка игры',
  [string]$Game = ''
)
$ErrorActionPreference = 'Stop'
if (-not $Game) {
  $Game = (Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\Bohemia Interactive\arma 3' -ErrorAction SilentlyContinue).main
  if (-not $Game) { $Game = 'H:\SteamLibrary\steamapps\common\Arma 3' }
}
if (-not (Test-Path -LiteralPath (Join-Path $Game 'arma3_x64.exe'))) { throw "Не найдена игра: $Game" }
if (-not (Test-Path -LiteralPath $Backup)) { throw "Нет резервной копии: $Backup" }
if ($Apply -and (Get-Process -Name arma3_x64, arma3server_x64 -ErrorAction SilentlyContinue)) { throw 'Arma 3 запущена. Закройте игру и сервер, потом повторите.' }

$mods = Get-ChildItem -LiteralPath $Backup -Directory | Where-Object Name -like '@*'
foreach ($m in $mods) {
  $dest = Join-Path $Game $m.Name
  if (Test-Path -LiteralPath $dest) { Write-Output ("есть      {0}" -f $m.Name); continue }
  $size = [math]::Round(((Get-ChildItem -LiteralPath $m.FullName -Recurse -File | Measure-Object Length -Sum).Sum) / 1MB, 1)
  if ($Apply) {
    Copy-Item -LiteralPath $m.FullName -Destination $dest -Recurse
    Write-Output ("скопирован {0} ({1} МБ)" -f $m.Name, $size)
  } else {
    Write-Output ("будет     {0} ({1} МБ)" -f $m.Name, $size)
  }
}
if (-not $Apply) { Write-Output 'Пробный прогон. Для копирования добавьте -Apply.' }
