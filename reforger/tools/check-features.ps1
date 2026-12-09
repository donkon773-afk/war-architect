param(
    [ValidateSet('runtime','runtimeoffline','runtimerestore','write','read','ambient','live','equipmentwrite','equipmentread','wcs')][string]$Mode = 'write',
    [string]$RunDirectory,
    [string[]]$AdditionalAddons = @(),
    [int]$TimeoutSeconds = 180,
    [ValidateRange(1024,65535)][int]$QaPort = 8098,
    [ValidateSet('Auto','None')][string]$CompatibilityFixes = 'Auto',
    [ValidateSet('everon','arland','kolguyev','takistan')][string]$Map = 'arland'
)
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
if(-not $RunDirectory) { $RunDirectory = Join-Path $root ('runtime\features-' + (Get-Date -Format 'yyyyMMdd-HHmmss')) }
$run = [IO.Path]::GetFullPath($RunDirectory)
if(-not $run.StartsWith((Join-Path $root 'runtime') + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'QA profile must be under reforger/runtime' }
$requestedAddons = @($AdditionalAddons | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().ToUpperInvariant() } | Select-Object -Unique)
foreach($id in $requestedAddons) { if($id -notmatch '^[A-F0-9]{16}$') { throw ('AdditionalAddons requires exact addon GUIDs: '+$id) } }
$installed = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games\ArmaReforger\addons'
$mapRoots = @(); if($Map -eq 'takistan') { $mapRoots = @('60B524F7A5AE96A8','61F0D506562D9BC9','615EEBD9BDFEEE9B') }
$roots = @(@('69A4D664A6284E06') + $mapRoots + $requestedAddons | Select-Object -Unique)
$closureText = & node (Join-Path $PSScriptRoot 'resolve-mods.js') $installed ($roots -join ',') --compatibility $CompatibilityFixes --source --stage-source (Join-Path $run 'addons')
$closureExit = $LASTEXITCODE
$closure = $closureText | ConvertFrom-Json
$utf8 = [Text.UTF8Encoding]::new($false)
$profile = Join-Path $run 'profile'
$addons = Join-Path $run 'addons'
New-Item -ItemType Directory -Path $run,$profile,$addons -Force | Out-Null
# Record the actual installed revision metadata, without assuming the latest
# Workshop version or changing any installed addon/package.
foreach($mod in $closure.orderedAddons) {
    $version = $null; $gameVersion = $null; $versionIssue = $null
    $metadataPath = Join-Path $mod.path 'ServerData.json'
    if(Test-Path -LiteralPath $metadataPath -PathType Leaf) {
        try {
            $metadata = Get-Content -LiteralPath $metadataPath -Raw -Encoding utf8 | ConvertFrom-Json
            if([string]$metadata.id -ine [string]$mod.id) { throw 'ServerData addon ID differs from addon.gproj' }
            $version = [string]$metadata.revision.version
            $gameVersion = [string]$metadata.revision.gameVersion
            if(-not $version) { $versionIssue = 'Installed revision version is missing' }
        } catch { $versionIssue = $_.Exception.Message }
    } else { $versionIssue = 'ServerData.json is unavailable; installed version is unknown' }
    $mod | Add-Member -NotePropertyName installedVersion -NotePropertyValue $version
    $mod | Add-Member -NotePropertyName gameVersion -NotePropertyValue $gameVersion
    $mod | Add-Member -NotePropertyName versionMetadataIssue -NotePropertyValue $versionIssue
}
$closurePath = Join-Path $run ('mod-closure-'+$Mode+'.json')
[IO.File]::WriteAllText($closurePath, ($closure | ConvertTo-Json -Depth 12), $utf8)
if($closureExit -ne 0 -or -not $closure.ok) { throw ('Incomplete addon dependencies; see '+$closurePath) }
$core = Join-Path $addons 'FracturedFrontier2038'
New-Item -ItemType Directory -Path $core -Force | Out-Null
foreach($entry in Get-ChildItem -LiteralPath (Join-Path $root 'addon') -Force) { Copy-Item -LiteralPath $entry.FullName -Destination $core -Recurse -Force }
if($Map -eq 'takistan') {
    $takistanCopy = Join-Path $addons 'FracturedFrontier2038Takistan'
    New-Item -ItemType Directory -Path $takistanCopy -Force | Out-Null
    foreach($entry in Get-ChildItem -LiteralPath (Join-Path $root 'takistan') -Force) { Copy-Item -LiteralPath $entry.FullName -Destination $takistanCopy -Recurse -Force }
}
if($QaPort -ne 8098) {
    # Only the isolated copied addon is modified; the player bridge is untouched.
    foreach($name in @('AW_CampaignSession.c','AW_WorldState.c','AW_BrainSession.c','AW_Protocol.c','AW_CampaignComponent.c')) {
        $file = Join-Path $core ('Scripts\Game\AW2038\'+$name)
        $content = [IO.File]::ReadAllText($file).Replace('http://127.0.0.1:8098/', ('http://127.0.0.1:'+$QaPort+'/'))
        [IO.File]::WriteAllText($file,$content,[Text.UTF8Encoding]::new($false))
    }
}
foreach($mod in $closure.orderedAddons) {
    if($mod.sourceManaged -or $mod.official) { continue }
    $link = Join-Path $addons $mod.id
    $legacyReaperLink = Join-Path $addons 'REAPER'
    if($mod.id -eq '69A4D664A6284E06' -and (Test-Path -LiteralPath $legacyReaperLink)) {
        if(Test-Path -LiteralPath $link) { throw 'Duplicate REAPER addon links in the QA profile; use a fresh run directory' }
        $link = $legacyReaperLink
    }
    if(Test-Path -LiteralPath $link) {
        $entry = Get-Item -LiteralPath $link
        if($entry.LinkType -ne 'Junction' -or $entry.Target -ne $mod.path) { throw ('Unexpected existing addon path: '+$link) }
    } else { New-Item -ItemType Junction -Path $link -Target $mod.path | Out-Null }
}
# Exactly one fixture is enabled. Reusing a QA profile must never activate a
# previous runtime/live/equipment test alongside the requested fixture.
$smokeMode = ''; if($Mode -eq 'runtimeoffline') { $smokeMode = 'offline' } elseif($Mode -eq 'runtimerestore') { $smokeMode = 'restore' }
[IO.File]::WriteAllText((Join-Path $profile 'AW2038-smoke.json'), (@{enabled=($Mode -like 'runtime*');mode=$smokeMode}|ConvertTo-Json -Compress),$utf8)
[IO.File]::WriteAllText((Join-Path $profile 'AW2038-feature-smoke.json'), (@{enabled=($Mode -notin @('live','runtime','runtimeoffline','runtimerestore','wcs'));mode=$Mode}|ConvertTo-Json -Compress),$utf8)
[IO.File]::WriteAllText((Join-Path $profile 'AW2038-live-smoke.json'), (@{enabled=($Mode -eq 'live')}|ConvertTo-Json -Compress),$utf8)
[IO.File]::WriteAllText((Join-Path $profile 'AW2038-mod-equipment.json'), '{"enabled":false}', $utf8)
[IO.File]::WriteAllText((Join-Path $profile 'AWC-wcs-smoke.json'), (@{enabled=($Mode -eq 'wcs')}|ConvertTo-Json -Compress),$utf8)
[IO.File]::WriteAllText((Join-Path $profile 'AWC-storage-smoke.json'), '{"enabled":false}', $utf8)
$exe='D:\SteamLibrary\steamapps\common\Arma Reforger\ArmaReforgerSteamDiag.exe'
$enabledIds = @(@($closure.loadedIds) + @('AAF0382038000001') | Select-Object -Unique)
if($Map -eq 'takistan') { $enabledIds = @($enabledIds + @('AAF0382038000002') | Select-Object -Unique) }
$worldResource = (Get-Content -LiteralPath (Join-Path $PSScriptRoot 'asset-worlds.json') -Raw | ConvertFrom-Json).maps.$Map.world
$argsList=@('-addonsDir',('"'+$addons+'"'),'-addons',($enabledIds -join ','),'-profile',('"'+$run+'"'),'-world',('"'+$worldResource+'"'),'-worldSystemsConfig','"{8DDC2A311929D52F}Configs/Systems/GameMasterSystems.conf"','-language','ru_ru','-window','-noFocus','-forceUpdate','-noSound','-maxFPS','30','-noThrow','-VMErrorMode','fatal')
$started=Get-Date
$process=Start-Process -FilePath $exe -WorkingDirectory ([IO.Path]::GetDirectoryName($exe)) -ArgumentList $argsList -WindowStyle Hidden -PassThru
$result=[ordered]@{mode=$Mode;map=$Map;pid=$process.Id;profile=$run;additionalAddonIds=$requestedAddons;addonIds=$enabledIds;dependencyClosure=$closurePath;passed=$false;errors=@()}
try {
    $deadline=(Get-Date).AddSeconds($TimeoutSeconds)
    while((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 2
        $log=Get-ChildItem -LiteralPath (Join-Path $run 'logs') -Filter console.log -Recurse -ErrorAction SilentlyContinue | Where-Object {$_.CreationTime -ge $started.AddSeconds(-1)} | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if($log) {
            $content=Get-Content -LiteralPath $log.FullName -Raw -Encoding utf8
            $result.log=$log.FullName
            $result.errors=@($content -split "`n" | Where-Object {$_ -match 'SCRIPT\s+\(E\)|AW2038_(FEATURE|LIVE|SMOKE|MOD)\] FAIL|AWC_(WCS|STORAGE)\] FAIL|GUI\s+\(E\):.*invalid slot'})
            $result.passed=$content.Contains('[AW2038_FEATURE] PASS '+$Mode+':')
            if($Mode -eq 'live') { $result.passed=$content.Contains('[AW2038_LIVE] PASS:') }
            if($Mode -eq 'runtime') { $result.passed=$content.Contains('[AW2038_SMOKE] PASS:') }
            if($Mode -eq 'runtimeoffline') { $result.passed=$content.Contains('[AW2038_SMOKE] PASS offline:') }
            if($Mode -eq 'runtimerestore') { $result.passed=$content.Contains('[AW2038_SMOKE] PASS restore:') }
            if($Mode -eq 'wcs') { $result.passed=$content.Contains('[AWC_WCS] PASS:') }
            if($result.errors.Count -gt 0 -or $result.passed) { break }
        }
        $process.Refresh();if($process.HasExited) { break }
    }
} finally {
    $owned=Get-CimInstance Win32_Process -Filter ('ProcessId='+$process.Id)
    if($owned -and $owned.ExecutablePath -eq $exe -and $owned.CommandLine.Contains($run)) { Stop-Process -Id $process.Id -Force }
}
$result|ConvertTo-Json -Depth 4|Set-Content -LiteralPath (Join-Path $run ($Mode+'-result.json')) -Encoding utf8
$result|ConvertTo-Json -Depth 4
if(-not $result.passed -or $result.errors.Count -gt 0) {exit 1}
