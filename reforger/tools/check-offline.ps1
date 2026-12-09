param(
    [ValidateRange(1024,65535)][int]$QaPort = 18098,
    [string]$AdditionalAddons = '6AC718E283A70A5E',
    [int]$TimeoutSeconds = 300
)
# Bridge-loss check: the game starts with an isolated QA bridge, the fixture
# signals READY_FOR_BRIDGE_STOP, this script stops only that owned bridge and
# the fixture verifies the /aw panel while the bridge is gone.
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
if($QaPort -eq 8098) { throw 'The player bridge port is reserved; use an isolated QA port' }
$run = Join-Path $root ('runtime\offline-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
& (Join-Path $PSScriptRoot 'qa-bridge.ps1') -Action Start -RunDirectory $run -Port $QaPort | Out-Host
$outFile = Join-Path $run 'check-features.stdout.log'
$features = Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',('"'+(Join-Path $PSScriptRoot 'check-features.ps1')+'"'),'-Mode','runtimeoffline','-RunDirectory',('"'+$run+'"'),'-QaPort',$QaPort,'-AdditionalAddons',$AdditionalAddons,'-TimeoutSeconds',$TimeoutSeconds) -WindowStyle Hidden -PassThru -RedirectStandardOutput $outFile
$stopped = $false
$deadline = (Get-Date).AddSeconds($TimeoutSeconds + 60)
while((Get-Date) -lt $deadline -and -not $features.HasExited) {
    Start-Sleep -Seconds 2
    if(-not $stopped) {
        $log = Get-ChildItem -LiteralPath (Join-Path $run 'logs') -Recurse -Filter script.log -ErrorAction SilentlyContinue | Select-Object -First 1
        if($log -and (Get-Content -LiteralPath $log.FullName -Raw -Encoding utf8).Contains('READY_FOR_BRIDGE_STOP')) {
            & (Join-Path $PSScriptRoot 'qa-bridge.ps1') -Action Stop -RunDirectory $run | Out-Host
            $stopped = $true
        }
    }
    $features.Refresh()
}
if(-not $stopped) { & (Join-Path $PSScriptRoot 'qa-bridge.ps1') -Action Stop -RunDirectory $run | Out-Host }
$features.WaitForExit(30000) | Out-Null
$result = Get-Content -LiteralPath (Join-Path $run 'runtimeoffline-result.json') -Raw | ConvertFrom-Json
[ordered]@{ profile = $run; bridgeStoppedMidGame = $stopped; passed = $result.passed; errors = $result.errors } | ConvertTo-Json -Depth 4
if(-not $result.passed -or -not $stopped) { exit 1 }
