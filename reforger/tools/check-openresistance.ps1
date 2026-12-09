param(
    [string]$RunDirectory,
    [ValidateSet('6AC718E283A70A5E', '6AA282336705EED2')][string]$RootAddonId = '6AC718E283A70A5E',
    [ValidateRange(15, 1800)][int]$TimeoutSeconds = 180,
    [ValidateSet('Auto','None')][string]$CompatibilityFixes = 'Auto',
    [switch]$Functional,
    [switch]$Localization,
    [switch]$ReloadProbe,
    [switch]$LegacyReloadProbe
)
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$runtime = Join-Path $root 'runtime'
$quick = [bool]$ReloadProbe -or [bool]$LegacyReloadProbe
if(($Functional -and $quick) -or ($ReloadProbe -and $LegacyReloadProbe)) { throw 'Choose only one storage check: full, quick reload, or legacy reload' }
if($Functional) { $TimeoutSeconds = [Math]::Max(300, $TimeoutSeconds) }
if(-not $RunDirectory) { $RunDirectory = Join-Path $runtime ('openresistance-standalone-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff')) }
$run = [IO.Path]::GetFullPath($RunDirectory).TrimEnd('\')
if(-not $run.StartsWith($runtime + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Standalone QA profile must be under reforger/runtime' }
if(Test-Path -LiteralPath $run) { throw 'RunDirectory must not exist: this check requires a fresh profile and never reuses saved games' }
# Reject a parent junction that would redirect the isolated profile elsewhere.
$ancestor = [IO.Path]::GetDirectoryName($run)
while($ancestor -and ($ancestor -eq $runtime -or $ancestor.StartsWith($runtime + '\', [StringComparison]::OrdinalIgnoreCase))) {
    if((Test-Path -LiteralPath $ancestor) -and ((Get-Item -LiteralPath $ancestor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'RunDirectory cannot be inside a junction or symbolic link' }
    $ancestor = [IO.Path]::GetDirectoryName($ancestor)
}
New-Item -ItemType Directory -Path $run | Out-Null
$profile = Join-Path $run 'profile'
$addons = Join-Path $run 'addons'
$utf8 = [Text.UTF8Encoding]::new($false)
$exe = 'D:\SteamLibrary\steamapps\common\Arma Reforger\ArmaReforgerSteamDiag.exe'
$world = '{360E2B0E9C588C7E}Worlds/AROR_Everon/AROR_Everon.ent'
$systems = '{C50579A2EC48E8EF}Configs/Systems/MissionSystems.conf'
$marker = '[AROR] No active save: waiting for an admin to create or load a playthrough'
$process = $null; $markerAt = $null
$result = [ordered]@{
    scope = 'setup boot only; no playthrough created'
    rootId = $RootAddonId; profile = $run; world = $world; worldSystemsConfig = $systems
    pid = $null; passed = $false; errors = @(); logs = @(); marker = $marker
    markerObservedAt = $null; postMarkerSeconds = 0; setupObservationComplete = $false; dependencyClosure = $null
    compatibilityFixes = $CompatibilityFixes; functional = [bool]$Functional; functionalPassed = $false
    localization = [bool]$Localization; localizationPassed = $false
    reloadProbe = [bool]$ReloadProbe; reloadPassed = $false
    legacyReloadProbe = [bool]$LegacyReloadProbe; legacyPassed = $false
}
if($Functional) { $result.scope = 'isolated storage and service-zone regression, including a QA-only native playthrough save/load' }
if($ReloadProbe) { $result.scope = 'isolated native reload diagnostic; does not replace the full inventory transfer/depletion regression' }
if($LegacyReloadProbe) { $result.scope = 'isolated native legacy missing-component-record migration; no user saves are read or modified' }
function Read-StandaloneLogs {
    $logs = @(Get-ChildItem -LiteralPath (Join-Path $run 'logs') -Filter console.log -Recurse -ErrorAction SilentlyContinue | Sort-Object FullName)
    $result.logs = @($logs | ForEach-Object { $_.FullName })
    $texts = @($logs | ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw -Encoding utf8 })
    return ($texts -join "`n")
}
try {
    New-Item -ItemType Directory -Path $profile,$addons | Out-Null
    if(-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'Arma Reforger diagnostic executable was not found' }
    $installed = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games\ArmaReforger\addons'
    $closureText = & node (Join-Path $PSScriptRoot 'resolve-mods.js') $installed $result.rootId --compatibility $CompatibilityFixes --source --stage-source $addons
    $closureExit = $LASTEXITCODE
    $closure = $closureText | ConvertFrom-Json
    foreach($mod in $closure.orderedAddons) {
        $version = $null; $gameVersion = $null; $issue = $null
        $metadataPath = Join-Path $mod.path 'ServerData.json'
        if(Test-Path -LiteralPath $metadataPath -PathType Leaf) {
            try {
                $metadata = Get-Content -LiteralPath $metadataPath -Raw -Encoding utf8 | ConvertFrom-Json
                if([string]$metadata.id -ine [string]$mod.id) { throw 'ServerData addon ID differs from addon.gproj' }
                $version = [string]$metadata.revision.version; $gameVersion = [string]$metadata.revision.gameVersion
                if(-not $version) { $issue = 'Installed revision version is missing' }
            } catch { $issue = $_.Exception.Message }
        } else { $issue = 'ServerData.json is unavailable; installed version is unknown' }
        $mod | Add-Member -NotePropertyName installedVersion -NotePropertyValue $version
        $mod | Add-Member -NotePropertyName gameVersion -NotePropertyValue $gameVersion
        $mod | Add-Member -NotePropertyName versionMetadataIssue -NotePropertyValue $issue
    }
    $result.dependencyClosure = $closure
    [IO.File]::WriteAllText((Join-Path $run 'mod-closure.json'), ($closure | ConvertTo-Json -Depth 12), $utf8)
    if($closureExit -ne 0 -or -not $closure.ok) { throw 'Incomplete OpenResistance dependencies; see mod-closure.json' }
    if(@(@($closure.orderedIds) + @($closure.externalIds) | Where-Object { $_ -in @('AAF0382038000001','AAF0382038000002') }).Count) { throw 'Standalone check must not depend on FracturedFrontier addons' }
    foreach($mod in $closure.orderedAddons) {
        if($mod.sourceManaged -or $mod.official) { continue }
        New-Item -ItemType Junction -Path (Join-Path $addons $mod.id) -Target $mod.path | Out-Null
    }
    $storageOptions = @{enabled=([bool]$Functional -or $quick);quickReload=$quick;legacyReload=[bool]$LegacyReloadProbe;dagrFixture=(($Functional -or $ReloadProbe) -and '595F2BF2F44836FB' -in $closure.loadedIds)}
    if($storageOptions.dagrFixture) {
        $rhsFixture = Get-Content -LiteralPath (Join-Path $root 'docs/rhs-inventory-persistence-regression.json') -Raw -Encoding utf8 | ConvertFrom-Json
        $prefabs = @($rhsFixture.prefabs)
        if(-not $prefabs.Count -or $prefabs.Count -gt 128) { throw 'RHS regression requires 1 to 128 explicit item prefabs' }
        foreach($prefab in $prefabs) {
            if($prefab -isnot [string] -or $prefab -notmatch '^\{[A-F0-9]{16}\}Prefabs/[^:]+\.et$' -or $prefab.Contains('..')) { throw 'Invalid RHS regression prefab' }
        }
        $storageOptions.rhsFixturePrefabs = $prefabs
    }
    [IO.File]::WriteAllText((Join-Path $profile 'AWC-storage-smoke.json'), ($storageOptions|ConvertTo-Json -Compress),$utf8)
    [IO.File]::WriteAllText((Join-Path $profile 'AWC-wcs-smoke.json'), '{"enabled":false}', $utf8)
    if($Localization) {
        if($RootAddonId -ne '6AC718E283A70A5E' -or $CompatibilityFixes -ne 'Auto') { throw 'Russian table display QA requires the full OpenResistance/WCS closure with compatibility fixes' }
        Copy-Item -LiteralPath (Join-Path $root 'docs/localization/native-table-cases.json') -Destination (Join-Path $profile 'AWC-localization-smoke.json')
    }
    # Functional QA may create and reload its own playthrough inside this fresh
    # profile. Ordinary setup checks leave playthrough creation disabled.
    $argsList = @('-addonsDir',('"'+$addons+'"'),'-addonDownloadDir',('"'+$addons+'"'),'-addons',($closure.loadedIds -join ','),
        '-profile',('"'+$run+'"'),'-world',('"'+$world+'"'),'-worldSystemsConfig',('"'+$systems+'"'),
        '-language','ru_ru','-window','-noFocus','-forceUpdate','-noSound','-maxFPS','30','-noThrow','-VMErrorMode','fatal')
    $started = Get-Date
    $process = Start-Process -FilePath $exe -WorkingDirectory ([IO.Path]::GetDirectoryName($exe)) -ArgumentList $argsList -WindowStyle Hidden -PassThru
    $result.pid = $process.Id
    $deadline = $started.AddSeconds($TimeoutSeconds)
    while((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 2
        $content = Read-StandaloneLogs
        $observedErrors = @($content -split "`n" | Where-Object { $_ -match 'SCRIPT\s*\(E\)|\(E\).*\[PERSISTENCE\]|Unknown class.*SCR_ConfigurableDialogUiButtonPreset|AWC_(STORAGE|RELOAD|LEGACY|RU)\] FAIL' })
        $result.errors = @(@($result.errors) + $observedErrors | Select-Object -Unique)
        if($content.Contains('Persistence system could not be initialized.')) { break }
        if(-not $markerAt -and $content.Contains($marker)) { $markerAt = Get-Date; $result.markerObservedAt = $markerAt.ToString('o') }
        $result.functionalPassed = $content.Contains('[AWC_STORAGE] PASS:')
        $result.reloadPassed = $content.Contains('[AWC_RELOAD] PASS:')
        $result.legacyPassed = $content.Contains('[AWC_LEGACY] PASS:')
        $result.localizationPassed = $content.Contains('[AWC_RU] PASS:') -and -not $content.Contains('[AWC_RU] FAIL:')
        # A nonfatal localization assertion must not prevent the independent
        # storage save/load fixture from finishing. Every error still fails this run.
        if((($Functional -or $quick) -and $content.Contains('[AWC_STORAGE] FAIL:')) -or ($ReloadProbe -and $content.Contains('[AWC_RELOAD] FAIL:')) -or ($LegacyReloadProbe -and $content.Contains('[AWC_LEGACY] FAIL:')) -or ($Localization -and -not $Functional -and -not $quick -and $content.Contains('[AWC_RU] FAIL:'))) { break }
        $process.Refresh()
        if($process.HasExited) { $result.errors += 'Game process exited before the setup observation window completed'; break }
        if($markerAt) {
            $result.postMarkerSeconds = ((Get-Date) - $markerAt).TotalSeconds
            if($result.postMarkerSeconds -ge 10) {
                $result.setupObservationComplete = $true
                if((-not $Functional -or $result.functionalPassed) -and (-not $ReloadProbe -or $result.reloadPassed) -and (-not $LegacyReloadProbe -or $result.legacyPassed) -and (-not $Localization -or $result.localizationPassed -or $content.Contains('[AWC_RU] FAIL:'))) {
                    $result.passed = ($result.errors.Count -eq 0)
                    break
                }
            }
        }
    }
    if((Get-Date) -ge $deadline -and (-not $result.setupObservationComplete -or ($Functional -and -not $result.functionalPassed) -or ($ReloadProbe -and -not $result.reloadPassed) -or ($LegacyReloadProbe -and -not $result.legacyPassed) -or ($Localization -and -not $result.localizationPassed))) { $result.errors += 'Timed out before setup observation and required functional/localization marker completed' }
} catch {
    $result.passed = $false; $result.errors += $_.Exception.Message
} finally {
    if($process) {
        try {
            $owned = Get-CimInstance Win32_Process -Filter ('ProcessId=' + $process.Id)
            $profileArgument = '(?:^|\s)-profile\s+"' + [regex]::Escape($run) + '"(?=\s|$)'
            if($owned) {
                if($owned.ExecutablePath -eq $exe -and $owned.CommandLine -match $profileArgument) { Stop-Process -Id $process.Id -Force }
                else { $result.passed = $false; $result.errors += 'Process ownership changed; cleanup refused to stop an unverified process' }
            }
        } catch { $result.passed = $false; $result.errors += ('Owned process cleanup failed: ' + $_.Exception.Message) }
    }
    $finalContent = Read-StandaloneLogs
    $scriptErrors = @($finalContent -split "`n" | Where-Object { $_ -match 'SCRIPT\s*\(E\)|\(E\).*\[PERSISTENCE\]|Unknown class.*SCR_ConfigurableDialogUiButtonPreset|AWC_(STORAGE|RELOAD|LEGACY|RU)\] FAIL' })
    if($scriptErrors.Count) { $result.passed = $false; $result.errors = @(@($result.errors) + $scriptErrors | Select-Object -Unique) }
    [IO.File]::WriteAllText((Join-Path $run 'standalone-result.json'), ($result | ConvertTo-Json -Depth 14), $utf8)
}
$result | ConvertTo-Json -Depth 14
if(-not $result.passed) { exit 1 }
