param(
    [string[]]$Maps = @('arland','everon','kolguyev','takistan'),
    [string]$AdditionalAddons = '6AC718E283A70A5E',
    [ValidateRange(1024,65535)][int]$QaPort = 18098
)
# Full isolated runtime fixture per map (own profile, own QA bridge, never the
# player bridge on 8098). Writes runtime\all-maps-<stamp>.json.
$ErrorActionPreference = 'Stop'
if($QaPort -eq 8098) { throw 'The player bridge port is reserved' }
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
& node (Join-Path $PSScriptRoot 'asset-build-rdb.js') 'takistan' | Out-Null
$summary = @()
foreach($map in $Maps) {
    $run = Join-Path $root ('runtime\map-' + $map + '-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    & (Join-Path $PSScriptRoot 'qa-bridge.ps1') -Action Start -RunDirectory $run -Port $QaPort | Out-Null
    $passed = $false; $errors = @()
    try {
        $out = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'check-features.ps1') -Mode runtime -Map $map -RunDirectory $run -QaPort $QaPort -AdditionalAddons $AdditionalAddons -TimeoutSeconds 300
        $result = Get-Content -LiteralPath (Join-Path $run 'runtime-result.json') -Raw | ConvertFrom-Json
        $passed = [bool]$result.passed; $errors = @($result.errors)
    } finally {
        & (Join-Path $PSScriptRoot 'qa-bridge.ps1') -Action Stop -RunDirectory $run | Out-Null
    }
    $log = Get-ChildItem -LiteralPath (Join-Path $run 'logs') -Recurse -Filter script.log -ErrorAction SilentlyContinue | Select-Object -First 1
    $smoke = @(); if($log) { $smoke = @(Get-Content -LiteralPath $log.FullName -Encoding utf8 | Where-Object { $_ -match 'AW2038_SMOKE|Sapper kit|Initial squad source' }) }
    $summary += [ordered]@{ map = $map; profile = $run; passed = $passed; errors = $errors; smoke = $smoke }
    Write-Output ($map + ': passed=' + $passed)
}
$file = Join-Path $root ('runtime\all-maps-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.json')
$summary | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $file -Encoding utf8
Write-Output $file
