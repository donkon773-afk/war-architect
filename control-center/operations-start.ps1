param([switch]$NoBrowser,[ValidateSet('operations','ground','campaign','becti')][string]$Page='operations')
$ErrorActionPreference='Stop'
$operationsPort=18792
$ready=$false
$restartPort=$null
$restartPid=$null
$node=(Get-Command node -ErrorAction Stop).Source
$identityJson=& $node (Join-Path $PSScriptRoot 'runtime-identity.js')
if ($LASTEXITCODE -ne 0) {throw 'Could not calculate Control Center build identity'}
$identity=$identityJson | ConvertFrom-Json
$occupiedOperationsPorts=@(Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | Select-Object -ExpandProperty LocalPort)
$expectedOperationsServer=Join-Path $PSScriptRoot 'operations-server.js'
foreach($candidatePort in @(18792,18793,18794,18795,18796,18797,18798,18799,18786)){
 if($candidatePort -notin $occupiedOperationsPorts){continue}
 try {$health=Invoke-RestMethod -Uri ('http://127.0.0.1:'+$candidatePort+'/health') -TimeoutSec 1} catch {continue}
 if($health.application -ne 'NeroAI Operations' -or $health.features -ne 'campaign-shop-becti-v7' -or $health.workspaceEmbed -ne $true){continue}
 $existingService=Get-CimInstance Win32_Process -Filter "ProcessId=$($health.pid)" -ErrorAction SilentlyContinue
 if(!$existingService -or $existingService.Name -ne 'node.exe' -or !$existingService.CommandLine -or !$existingService.CommandLine.Contains('operations-server.js')){continue}
 if($existingService.CommandLine.Contains($expectedOperationsServer) -and $health.instanceId -eq $identity.instanceId -and $health.buildId -eq $identity.buildId){
  $operationsPort=$candidatePort;$ready=$true;break
 }
 $sessionFile=Join-Path $PSScriptRoot ('data\operations-session-'+$candidatePort+'.json')
 if($candidatePort -eq 18786){$sessionFile=Join-Path $PSScriptRoot 'data\operations-session.json'}
 if($null -eq $restartPid -and $health.busy -eq $false -and (Test-Path -LiteralPath $sessionFile)){
  try {$session=Get-Content -LiteralPath $sessionFile -Raw | ConvertFrom-Json;if($session.pid -eq $health.pid -and $session.application -eq 'NeroAI Operations'){$restartPort=$candidatePort;$restartPid=[int]$health.pid}} catch {}
 }
}
if (-not $ready -and $null -ne $restartPid) {
 # Reuse the same origin for existing operation-editor tabs and their browser storage.
 Stop-Process -Id $restartPid -Force
 for($attempt=0;$attempt -lt 25;$attempt++){
  Start-Sleep -Milliseconds 200
  $stillListening=@(Get-NetTCPConnection -State Listen -LocalPort $restartPort -ErrorAction SilentlyContinue).Count -gt 0
  if(-not $stillListening){break}
 }
}
if (-not $ready) {
    $availablePort=if($null -ne $restartPort){$restartPort}else{@(18792,18793,18794,18795,18796,18797,18798,18799,18786) | Where-Object {$_ -notin $occupiedOperationsPorts} | Select-Object -First 1}
    if (-not $availablePort) {throw 'Все порты конструктора операций заняты. Работающие окна сохранены.'}
    $operationsPort=[int]$availablePort
    $currentShell=Join-Path $PSHOME 'pwsh.exe'
    if (Test-Path -LiteralPath $currentShell) {$env:NEROAI_PWSH=$currentShell}
    $logs=Join-Path $PSScriptRoot 'logs'
    New-Item -ItemType Directory -Path $logs -Force | Out-Null
    $previousOperationsPort=$env:NEROAI_OPERATIONS_PORT
    $env:NEROAI_OPERATIONS_PORT=[string]$operationsPort
    $app=Start-Process -FilePath $node -ArgumentList ('"'+(Join-Path $PSScriptRoot 'operations-server.js')+'"') -WorkingDirectory $PSScriptRoot -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $logs "operations-$operationsPort.stdout.log") -RedirectStandardError (Join-Path $logs "operations-$operationsPort.stderr.log")
    $env:NEROAI_OPERATIONS_PORT=$previousOperationsPort
    for ($attempt=0;$attempt -lt 30;$attempt++) {
        Start-Sleep -Milliseconds 200
        $app.Refresh()
        if ($app.HasExited) {throw 'Не удалось открыть конструктор операций.'}
        try {$health=Invoke-RestMethod -Uri ('http://127.0.0.1:'+$operationsPort+'/health') -TimeoutSec 1;if ($health.application -eq 'NeroAI Operations' -and $health.pid -eq $app.Id -and $health.instanceId -eq $identity.instanceId -and $health.buildId -eq $identity.buildId) {$ready=$true;break}} catch {}
    }
    if (-not $ready) {throw 'Конструктор операций не ответил или запущена другая версия.'}
}
if (-not $NoBrowser) {& (Join-Path $PSScriptRoot 'start.ps1') -View $Page}
