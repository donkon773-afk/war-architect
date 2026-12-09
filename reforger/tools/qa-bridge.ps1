param(
    [ValidateSet('Start','Stop','Restart')][string]$Action = 'Start',
    [Parameter(Mandatory=$true)][string]$RunDirectory,
    [switch]$Live,
    [ValidateRange(1024,65535)][int]$Port = 8098,
    [string]$MacsRoot = (Join-Path $env:USERPROFILE 'Desktop\ИИ\JevLuna_Commander')
)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$run=[IO.Path]::GetFullPath($RunDirectory)
if(-not $run.StartsWith((Join-Path $root 'runtime')+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'QA directory must be inside reforger/runtime' }
$bridge=Join-Path $root 'bridge\server.js'
$recordPath=Join-Path $run 'qa-bridge-process.json'
if($Action -in @('Stop','Restart')) {
    $record=Get-Content -LiteralPath $recordPath -Raw|ConvertFrom-Json
    if($record.profile -ne $run -or $record.path -ne $bridge) {throw 'QA process record does not match the requested profile'}
    $owned=Get-CimInstance Win32_Process -Filter ('ProcessId='+$record.pid)
    if($owned) {
        if($owned.Name -ne 'node.exe' -or -not $owned.CommandLine.Contains($bridge) -or -not $owned.CommandLine.Contains($run)) {throw 'QA process identity mismatch; nothing stopped'}
        Stop-Process -Id $record.pid
        Write-Output ('Stopped owned QA bridge '+$record.pid)
    }
}
if($Action -eq 'Stop') {return}
if(Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue) {throw 'Requested port is occupied; no existing service was changed'}
New-Item -ItemType Directory -Path $run -Force|Out-Null
$arguments=@(('"'+$bridge+'"'),'--port',$Port,'--campaign-state-dir',('"'+(Join-Path $run 'campaign')+'"'),'--world-state-dir',('"'+(Join-Path $run 'world')+'"'))
if($Live) {$arguments+=@('--live','--macs-root',('"'+$MacsRoot+'"'))}
$stamp=Get-Date -Format 'yyyyMMdd-HHmmss'
$process=Start-Process -FilePath (Get-Command node).Source -ArgumentList $arguments -WorkingDirectory $root -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $run ($stamp+'-bridge.stdout.log')) -RedirectStandardError (Join-Path $run ($stamp+'-bridge.stderr.log'))
@{pid=$process.Id;path=$bridge;profile=$run;live=[bool]$Live;port=$Port}|ConvertTo-Json|Set-Content -LiteralPath $recordPath -Encoding utf8
$health=$null
for($i=0;$i -lt 30;$i++) {
    Start-Sleep -Milliseconds 200
    try {$health=Invoke-RestMethod -Uri ('http://127.0.0.1:'+$Port+'/health') -TimeoutSec 1;break}catch{}
    $process.Refresh();if($process.HasExited){break}
}
if(-not $health -or -not $health.world -or -not $health.campaign) {throw ('QA bridge did not become ready; see logs in '+$run)}
@{mode=$health.mode;provider=$health.provider;pid=$process.Id;profile=$run}|ConvertTo-Json -Depth 4
