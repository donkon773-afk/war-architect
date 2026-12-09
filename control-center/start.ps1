param([ValidateSet('launcher','designer','operations','ground','campaign','becti')][string]$View='launcher',[switch]$NoBrowser)
$ErrorActionPreference='Stop'
& (Join-Path $PSScriptRoot 'operations-start.ps1') -NoBrowser
$currentShell=Join-Path $PSHOME 'pwsh.exe'
if (Test-Path -LiteralPath $currentShell) {$env:NEROAI_PWSH=$currentShell}
$node=(Get-Command node -ErrorAction Stop).Source
$identityJson=& $node (Join-Path $PSScriptRoot 'runtime-identity.js')
if ($LASTEXITCODE -ne 0) {throw 'Could not calculate Control Center build identity'}
$identity=$identityJson | ConvertFrom-Json
$sessionPath=Join-Path $PSScriptRoot 'data\session.json'
$ready=$false
if (Test-Path -LiteralPath $sessionPath) {
    $session=Get-Content -LiteralPath $sessionPath -Raw | ConvertFrom-Json
    $processInfo=Get-CimInstance Win32_Process -Filter "ProcessId=$($session.pid)" -ErrorAction SilentlyContinue
    $listenerOwnsPort=@(Get-NetTCPConnection -State Listen -LocalPort $session.port -ErrorAction SilentlyContinue | Where-Object OwningProcess -eq $session.pid).Count -gt 0
    if ($processInfo -and $processInfo.Name -eq 'node.exe' -and $processInfo.CommandLine -match '(?i)control-center[\\/]server\.js' -and $listenerOwnsPort) {
        try {
            $health=Invoke-RestMethod -Uri "http://127.0.0.1:$($session.port)/health" -TimeoutSec 2
            $ready=$health.application -eq $identity.application -and $health.instanceId -eq $identity.instanceId -and $health.buildId -eq $identity.buildId
        } catch {}
        if (-not $ready) {
            # Keep live game launches untouched. An idle recorded server can be
            # replaced in place so existing local browser storage stays on the same origin.
            try {
                $page=Invoke-WebRequest -Uri "http://127.0.0.1:$($session.port)/" -TimeoutSec 2 -UseBasicParsing
                $sessionToken=[regex]::Match($page.Content,'const SESSION=["'']([a-f0-9]{48})["'']')
                if ($sessionToken.Success) {
                    $state=Invoke-RestMethod -Uri "http://127.0.0.1:$($session.port)/api/state" -Headers @{'x-nero-session'=$sessionToken.Groups[1].Value} -TimeoutSec 5
                    if ($state.running -eq $false -and $state.job.status -ne 'running') {
                        Stop-Process -Id $session.pid -Force
                        for ($attempt=0;$attempt -lt 25;$attempt++) {
                            Start-Sleep -Milliseconds 200
                            $stillListening=@(Get-NetTCPConnection -State Listen -LocalPort $session.port -ErrorAction SilentlyContinue | Where-Object OwningProcess -eq $session.pid).Count -gt 0
                            if (-not $stillListening) {break}
                        }
                    }
                }
            } catch {}
        }
    }
}
if (-not $ready) {
    $logPath=Join-Path $PSScriptRoot 'logs'
    New-Item -ItemType Directory -Path $logPath -Force | Out-Null
    $app=Start-Process -FilePath $node -ArgumentList ('"'+(Join-Path $PSScriptRoot 'server.js')+'"') -WorkingDirectory $PSScriptRoot -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $logPath 'app.stdout.log') -RedirectStandardError (Join-Path $logPath 'app.stderr.log')
    for ($attempt=0;$attempt -lt 30;$attempt++) {
        Start-Sleep -Milliseconds 200
        $app.Refresh()
        if ($app.HasExited) {throw 'Control Center failed to start'}
        if (Test-Path -LiteralPath $sessionPath) {$session=Get-Content -LiteralPath $sessionPath -Raw | ConvertFrom-Json; if ($session.pid -eq $app.Id) {$ready=$true;break}}
    }
    if (-not $ready) {throw 'Control Center startup timed out'}
}
$url="http://127.0.0.1:$($session.port)/?v=$($identity.buildId)"
if ($View -eq 'designer') {
    $saved=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'data\profiles.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $worldId=[Uri]::EscapeDataString([string]$saved.selected.map)
    $url="http://127.0.0.1:$($session.port)/?tab=maps&world=$worldId&v=$($identity.buildId)"
}
if ($View -in @("operations","ground","campaign","becti")) {$url="http://127.0.0.1:$($session.port)/?tab=operations&operation=$View&v=$($identity.buildId)"}
if (-not $NoBrowser) {
    $edgePath=Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'
    if (Test-Path -LiteralPath $edgePath) {Start-Process -FilePath $edgePath -ArgumentList @('--app='+$url) -WindowStyle Normal | Out-Null} else {Start-Process $url | Out-Null}
}
