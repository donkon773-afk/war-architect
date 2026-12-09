param(
    [Parameter(Mandatory=$true)][string]$FixtureFile,
    [Parameter(Mandatory=$true)][string]$RunDirectory,
    [switch]$ReadOnly,
    [int]$TimeoutSeconds = 300
)
$ErrorActionPreference = 'Stop'
$started = $false
try {
    & (Join-Path $PSScriptRoot 'qa-bridge.ps1') -Action Start -RunDirectory $RunDirectory
    $started = $true
    if(-not $ReadOnly) {
        & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'check-mod-equipment.ps1') -Mode write -FixtureFile $FixtureFile -RunDirectory $RunDirectory -TimeoutSeconds $TimeoutSeconds
        if($LASTEXITCODE -ne 0) { throw 'Native mod write verification failed; see write-result.json' }
    }
    # Check the native parser against the external input, not only against its
    # own proof. This catches nonzero field defaults surviving an explicit zero.
    $requested = Get-Content -LiteralPath $FixtureFile -Raw -Encoding utf8 | ConvertFrom-Json
    $proof = Get-Content -LiteralPath (Join-Path $RunDirectory 'profile\AW2038-mod-equipment-proof.json') -Raw -Encoding utf8 | ConvertFrom-Json
    if($proof.cases.Count -ne $requested.cases.Count) { throw 'Native proof case count differs from fixture' }
    for($i=0;$i -lt $requested.cases.Count;$i++) {
        $want=$requested.cases[$i]; $actual=$proof.cases[$i].test
        foreach($key in @('id','prefab','kind','weaponPrefab','attachmentPrefab')) {
            if([string]$actual.$key -cne [string]$want.$key) { throw ('Native proof changed fixture field '+$key) }
        }
        if($actual.rounds -ne $want.rounds -or [Math]::Abs([double]$actual.fuelFraction-[double]$want.fuelFraction) -gt 0.000001) { throw 'Native proof changed requested ammunition/fuel mutation' }
        if([bool]$actual.requireAmmo -ne [bool]$want.requireAmmo -or [bool]$actual.requireFuel -ne [bool]$want.requireFuel -or [bool]$actual.requireSmoke -ne [bool]$want.requireSmoke) { throw 'Native proof changed required coverage' }
    }
    if(-not $ReadOnly) { & (Join-Path $PSScriptRoot 'qa-bridge.ps1') -Action Restart -RunDirectory $RunDirectory }
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'check-mod-equipment.ps1') -Mode read -FixtureFile $FixtureFile -RunDirectory $RunDirectory -TimeoutSeconds $TimeoutSeconds
    if($LASTEXITCODE -ne 0) { throw 'Native mod read verification failed; see read-result.json' }
} finally {
    if($started) { & (Join-Path $PSScriptRoot 'qa-bridge.ps1') -Action Stop -RunDirectory $RunDirectory }
}
