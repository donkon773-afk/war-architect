# War Architect Control Center: start | stop | restart (used by the desktop shortcuts).
# start   - the usual start.ps1: reuses a healthy center, opens its window.
# stop    - stops this copy's center and operations editor (matched by full path).
#           Refuses while a game launch is being prepared, unless -Force.
#           The NeroAI bridge, Jev-Luna and Arma are left running.
# restart - stop, then start (loads updated server code).
# WA_QUIET=1 - no pop-ups (messages go to the console): for tests.
param([ValidateSet('start','stop','restart')][string]$Action='start',[switch]$Force)
$ErrorActionPreference='Stop'
$center=Join-Path $PSScriptRoot 'server.js'
$operations=Join-Path $PSScriptRoot 'operations-server.js'
$logFile=Join-Path $PSScriptRoot 'logs\ctl.log'

function Write-Log([string]$text) {
    New-Item -ItemType Directory -Path (Split-Path $logFile) -Force | Out-Null
    Add-Content -LiteralPath $logFile -Value ((Get-Date).ToString('yyyy-MM-dd HH:mm:ss')+" [$Action] $text") -Encoding UTF8
}

function Notify([string]$text,[int]$icon=64) {
    Write-Log $text
    if ($env:WA_QUIET) {Write-Output $text;return}
    try {(New-Object -ComObject WScript.Shell).Popup($text,5,'War Architect',$icon) | Out-Null} catch {}
}

function Get-OwnServers {
    @(Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue |
        Where-Object {$_.CommandLine -and ($_.CommandLine.Contains($center) -or $_.CommandLine.Contains($operations))})
}

# A launch in progress builds missions and installs PBOs: stopping the center mid-way would leave it half done.
function Test-LaunchRunning {
    $sessionPath=Join-Path $PSScriptRoot 'data\session.json'
    if (-not (Test-Path -LiteralPath $sessionPath)) {return $false}
    try {
        $session=Get-Content -LiteralPath $sessionPath -Raw | ConvertFrom-Json
        $origin="http://127.0.0.1:$($session.port)"
        $page=(Invoke-WebRequest -UseBasicParsing -Uri "$origin/" -TimeoutSec 3).Content
        $token=[regex]::Match($page,'const SESSION="([0-9a-f]+)"').Groups[1].Value
        if (-not $token) {return $false}
        $state=Invoke-RestMethod -Uri "$origin/api/state" -Headers @{'X-Nero-Session'=$token;'Origin'=$origin} -TimeoutSec 15
        return ($state.job.status -eq 'running')
    } catch {return $false}
}

function Stop-Center {
    $own=Get-OwnServers
    if (-not $own.Count) {return $false}
    if (-not $Force -and (Test-LaunchRunning)) {throw 'Идёт подготовка запуска игры. Дождитесь её окончания и повторите.'}
    foreach ($p in $own) {try {Stop-Process -Id $p.ProcessId -Force} catch {}}
    $deadline=(Get-Date).AddSeconds(8)
    while ((Get-OwnServers).Count -and (Get-Date) -lt $deadline) {Start-Sleep -Milliseconds 250}
    if ((Get-OwnServers).Count) {throw 'Не все процессы центра завершились. Повторите выключение.'}
    Write-Log ('stopped pids '+(($own | ForEach-Object {$_.ProcessId}) -join ','))
    return $true
}

function Start-Center {
    & (Join-Path $PSScriptRoot 'start.ps1')
    Write-Log 'started'
}

try {
    switch ($Action) {
        'start' {Start-Center}
        'stop' {
            if (Stop-Center) {Notify 'Центр War Architect выключен. Мост NeroAI, MACS и Arma не затронуты.'}
            else {Notify 'Центр War Architect не был запущен.'}
        }
        'restart' {
            Stop-Center | Out-Null
            Start-Sleep -Milliseconds 500
            Start-Center
            Notify 'Центр War Architect перезапущен.'
        }
    }
} catch {
    Notify ('War Architect: '+$_.Exception.Message) 16
    exit 1
}
