param(
    [ValidateSet('everon','arland','kolguyev','takistan')][string]$Map = 'arland',
    [switch]$Smoke,
    [ValidateRange(1,3600)][int]$TimeoutSeconds = 180
)
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$userAddons = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games\ArmaReforger\addons'
$requiredIds = @('69A4D664A6284E06')
if($Map -eq 'takistan') { $requiredIds += @('60B524F7A5AE96A8','61F0D506562D9BC9','615EEBD9BDFEEE9B') }
$dependencies = @()
foreach($guid in $requiredIds) {
    $found = $null
    foreach($folder in @(Get-ChildItem -LiteralPath $userAddons -Directory -ErrorAction SilentlyContinue)) {
        $projectPath = Join-Path $folder.FullName 'addon.gproj'
        if(-not (Test-Path -LiteralPath $projectPath -PathType Leaf)) { continue }
        if((Get-Content -LiteralPath $projectPath -Raw) -match ('(?im)^\s*GUID\s+"'+[regex]::Escape($guid)+'"')) { $found = $folder.FullName; break }
    }
    if(-not $found) {
        if($guid -eq '69A4D664A6284E06') { throw 'Missing mandatory REAPER AiHelicopters (69A4D664A6284E06). Install the Workshop dependency before native source validation.' }
        throw ('Missing Takistan Workshop dependency '+$guid+'. Source validation was not started.')
    }
    $dependencies += @{Guid=$guid;Path=$found}
}
# Refresh the existing source resource index before copying a coherent test addon.
# The installed player addon is never copied or used as the campaign under test.
& node (Join-Path $PSScriptRoot 'asset-build-rdb.js') 'addon' | Out-Null
if($LASTEXITCODE -ne 0) { throw 'Core source resource index build failed' }
if($Map -eq 'takistan') {
    & node (Join-Path $PSScriptRoot 'asset-build-rdb.js') 'takistan' | Out-Null
    if($LASTEXITCODE -ne 0) { throw 'Takistan source resource index build failed' }
}
$runDir = Join-Path $root ('runtime\world-' + $Map + '-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [Guid]::NewGuid().ToString('N').Substring(0,6))
$profileDir = Join-Path $runDir 'profile'
$addonsDir = Join-Path $runDir 'addons'
New-Item -ItemType Directory -Path $profileDir,$addonsDir -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $root 'addon') -Destination (Join-Path $addonsDir 'FracturedFrontier2038') -Recurse
foreach($dependency in $dependencies) {
    $linkPath = Join-Path $addonsDir ('Workshop_'+$dependency.Guid)
    New-Item -ItemType Junction -Path $linkPath -Target $dependency.Path -ErrorAction Stop | Out-Null
}
if ($Smoke) { '{"enabled":true}' | Set-Content -LiteralPath (Join-Path $profileDir 'AW2038-smoke.json') -Encoding ascii }
$manifest = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'asset-worlds.json') -Raw | ConvertFrom-Json
$world = $manifest.maps.$Map.world
$enabledAddons = '69A4D664A6284E06,AAF0382038000001'
if ($Map -eq 'takistan') {
    Copy-Item -LiteralPath (Join-Path $root 'takistan') -Destination (Join-Path $addonsDir 'FracturedFrontier2038Takistan') -Recurse
    $enabledAddons += ',60B524F7A5AE96A8,61F0D506562D9BC9,615EEBD9BDFEEE9B,AAF0382038000002'
}
$exe = 'D:\SteamLibrary\steamapps\common\Arma Reforger\ArmaReforgerSteamDiag.exe'
$arguments = @('-addonsDir',('"'+$addonsDir+'"'),'-addonDownloadDir',('"'+$runDir+'"'),'-addons',$enabledAddons,'-profile',('"'+$runDir+'"'),'-world',('"'+$world+'"'),'-worldSystemsConfig','"{8DDC2A311929D52F}Configs/Systems/GameMasterSystems.conf"','-window','-noFocus','-forceUpdate','-noSound','-maxFPS','20','-noThrow','-VMErrorMode','fatal')
$process = Start-Process -FilePath $exe -WorkingDirectory ([IO.Path]::GetDirectoryName($exe)) -ArgumentList $arguments -WindowStyle Hidden -PassThru
$result = [ordered]@{map=$Map;pid=$process.Id;profile=$runDir;sourceAddon=(Join-Path $addonsDir 'FracturedFrontier2038');dependencyGuids=$requiredIds;nativeReady=$false;campaignInitialized=$false;smokePassed=$false;scriptErrors=@()}
try {
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 2
        $log = Get-ChildItem -LiteralPath (Join-Path $runDir 'logs') -Filter console.log -Recurse -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($log) {
            $content = Get-Content -LiteralPath $log.FullName -Raw
            $result.log = $log.FullName
            $result.nativeReady = $content.Contains('[AW2038_RUNTIME] ready:')
            $result.campaignInitialized = $content.Contains('Campaign HTTP INIT OK')
            $result.smokePassed = $content.Contains('[AW2038_SMOKE] PASS:')
            $result.scriptErrors = @($content -split "`n" | Where-Object {$_ -match 'SCRIPT\s+\(E\)|AW2038_SMOKE\] FAIL|GUI\s+\(E\):.*invalid slot'})
            if ($result.scriptErrors.Count -gt 0) { break }
            if ($Smoke -and $result.smokePassed) { break }
            if (-not $Smoke -and $result.nativeReady -and $result.campaignInitialized) { break }
        }
        $process.Refresh()
        if ($process.HasExited) { break }
    }
} finally {
    $owned = Get-CimInstance Win32_Process -Filter ('ProcessId=' + $process.Id)
    if ($owned -and $owned.ExecutablePath -eq $exe -and $owned.CommandLine.Contains($runDir)) { Stop-Process -Id $process.Id -Force }
}
$result | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $runDir 'world-result.json') -Encoding utf8
$result | ConvertTo-Json -Depth 4
if (-not $result.nativeReady -or -not $result.campaignInitialized -or $result.scriptErrors.Count -gt 0 -or ($Smoke -and -not $result.smokePassed)) { exit 1 }
