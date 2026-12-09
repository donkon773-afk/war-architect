param(
    [ValidateSet('everon','arland','kolguyev','takistan')][string]$Map = 'arland',
    [switch]$LaunchGame,
    [switch]$Mock,
    [string]$MacsRoot = (Join-Path $env:USERPROFILE 'Desktop\ИИ\JevLuna_Commander'),
    [string]$Coalition = 'US,UK,AU,LOCAL_ALLIED',
    [string]$AdditionalAddons = '',
    [ValidateSet('Auto','None')][string]$CompatibilityFixes = 'Auto',
    # Separate save set (e.g. 'marsoc' from tools/migrate-squad-marsoc.js, or a new name for a fresh campaign).
    [ValidatePattern('^$|^[a-z0-9][a-z0-9-]{0,31}$')][string]$SaveSlot = '',
    # Test-only: the game module always talks to 8098, so -LaunchGame requires it.
    [ValidateRange(1024,65535)][int]$BridgePort = 8098
)
$ErrorActionPreference = 'Stop'
if($LaunchGame -and $BridgePort -ne 8098) { throw 'The game module connects to port 8098; -BridgePort is for launcher tests without -LaunchGame' }
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$addons = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games\ArmaReforger\addons'
if($Coalition -notmatch '^[A-Za-z0-9_.:-]+(,[A-Za-z0-9_.:-]+)*$') { throw 'Invalid coalition faction keys' }
if($AdditionalAddons -and $AdditionalAddons -notmatch '^[A-Fa-f0-9]{16}(,[A-Fa-f0-9]{16})*$') { throw 'AdditionalAddons requires comma-separated Workshop GUIDs' }
$coalitionKeys = @($Coalition.Split(','))
if($coalitionKeys.Count -gt 32 -or @($coalitionKeys | Select-Object -Unique).Count -ne $coalitionKeys.Count) { throw 'Coalition requires 1 to 32 unique faction keys' }
foreach($key in $coalitionKeys) { if($key -notmatch '^[A-Za-z0-9][A-Za-z0-9_.:-]{0,79}$') { throw 'Invalid coalition faction key' } }

$required = @('69A4D664A6284E06')
if($Map -eq 'takistan') { $required += @('60B524F7A5AE96A8','61F0D506562D9BC9','615EEBD9BDFEEE9B') }
if($AdditionalAddons) { $required += $AdditionalAddons.Split(',') }
$rootIds = ($required | Select-Object -Unique) -join ','
# Source metadata selects packages; gameplay resolves installed copies below.
$planJson = & node (Join-Path $PSScriptRoot 'resolve-mods.js') $addons $rootIds --compatibility $CompatibilityFixes --source
$plan = $planJson | ConvertFrom-Json
if($LASTEXITCODE -ne 0 -or -not $plan.ok) { throw ('Selected mods have incomplete dependencies: '+$planJson) }
$missingPackages = @()
if(-not (Test-Path -LiteralPath (Join-Path $addons 'FracturedFrontier2038_AAF0382038000001\addon.gproj'))) { $missingPackages += 'addon' }
if($Map -eq 'takistan' -and -not (Test-Path -LiteralPath (Join-Path $addons 'FracturedFrontier2038Takistan_AAF0382038000002\addon.gproj'))) { $missingPackages += 'takistan' }
foreach($fix in $plan.orderedAddons | Where-Object { $_.sourceManaged }) {
    $folder = 'FracturedFrontierCompatCore_AAF0382038000003'; $package = 'compat-core'
    if($fix.id -eq 'AAF0382038000004') { $folder = 'FracturedFrontierCompatWCS_AAF0382038000004'; $package = 'compat-wcs' }
    if($fix.id -eq 'AAF0382038000005') { $folder = 'FracturedFrontierCompatRHS_AAF0382038000005'; $package = 'compat-rhs' }
    if(-not (Test-Path -LiteralPath (Join-Path $addons ($folder+'\addon.gproj')))) { $missingPackages += $package }
}
if($missingPackages.Count) { & (Join-Path $PSScriptRoot 'install-campaign.ps1') -AddonsDirectory $addons -Packages $missingPackages }
$dependencyJson = & node (Join-Path $PSScriptRoot 'resolve-mods.js') $addons $rootIds --compatibility $CompatibilityFixes
$dependencyClosure = $dependencyJson | ConvertFrom-Json
if($LASTEXITCODE -ne 0 -or -not $dependencyClosure.ok) {
    throw ('Selected mods have missing, duplicate or cyclic dependencies. The game and bridge were not started. Details: '+$dependencyJson)
}
$runDir = Join-Path $root 'runtime\player'
if($BridgePort -ne 8098) { $runDir = Join-Path $root ('runtime\launcher-test-'+$BridgePort) }
$playerProfileDir = Join-Path $runDir 'profile'
$slotSuffix = ''; if($SaveSlot) { $slotSuffix = '-' + $SaveSlot }
$campaignSaves = [IO.Path]::GetFullPath((Join-Path $root ('runtime\player-saves'+$slotSuffix)))
$worldSaves = [IO.Path]::GetFullPath((Join-Path $root ('runtime\player-world-saves'+$slotSuffix)))
$bridge = [IO.Path]::GetFullPath((Join-Path $root 'bridge\server.js'))
New-Item -ItemType Directory -Path $runDir,$playerProfileDir -Force | Out-Null
function Get-LaunchArgument([string[]]$Tokens, [string]$Name) {
    for($index=0; $index -lt $Tokens.Count-1; $index++) { if($Tokens[$index] -ceq $Name) { return $Tokens[$index+1] } }
    return ''
}
function Test-AbsolutePathMatch([string]$Actual, [string]$Expected) {
    if(-not $Actual -or -not [IO.Path]::IsPathRooted($Actual)) { return $false }
    try { return [string]::Equals([IO.Path]::GetFullPath($Actual), $Expected, [StringComparison]::OrdinalIgnoreCase) } catch { return $false }
}
function Assert-PlayerBridge($Health) {
    if(-not $Health.ok -or $Health.protocolVersion -ne 1 -or -not $Health.campaign -or -not $Health.world -or $Health.mode -ne $desiredMode) {
        throw 'Port 8098 does not provide the expected campaign/world bridge and mode. No existing process was stopped.'
    }
    # Keep storage paths private to local process metadata rather than HTTP health.
    try { $owners = @(Get-NetTCPConnection -LocalPort $BridgePort -State Listen -ErrorAction Stop | Select-Object -ExpandProperty OwningProcess -Unique) } catch { throw 'Cannot verify the owner of port 8098. Refusing to reuse an unverified save directory; no process was stopped.' }
    if($owners.Count -ne 1) { throw 'Port 8098 has an ambiguous owner. No existing process was stopped.' }
    $owner = Get-CimInstance Win32_Process -Filter ('ProcessId='+$owners[0])
    if(-not $owner -or -not $owner.CommandLine -or [IO.Path]::GetFileName($owner.ExecutablePath) -ine 'node.exe') { throw 'Port 8098 is not the expected readable Node bridge process.' }
    $tokens = @([regex]::Matches($owner.CommandLine, '"([^"]*)"|(\S+)') | ForEach-Object { if($_.Groups[1].Success) { $_.Groups[1].Value } else { $_.Groups[2].Value } })
    if($tokens.Count -lt 2 -or -not (Test-AbsolutePathMatch $tokens[1] $bridge)) { throw 'Port 8098 belongs to another bridge checkout. No existing process was stopped.' }
    if(-not (Test-AbsolutePathMatch (Get-LaunchArgument $tokens '--campaign-state-dir') $campaignSaves) -or -not (Test-AbsolutePathMatch (Get-LaunchArgument $tokens '--world-state-dir') $worldSaves)) {
        throw 'Port 8098 uses another campaign/world save set. Close that bridge and rerun this launcher to preserve the correct player session; no process was stopped.'
    }
    $runningCoalition = Get-LaunchArgument $tokens '--coalition'
    if(-not $runningCoalition -or (($runningCoalition.Split(',') | Sort-Object) -join ',') -cne (($coalitionKeys | Sort-Object) -join ',')) { throw 'Port 8098 uses another coalition configuration. Restart the bridge explicitly before changing player faction catalogs.' }
    return $owner
}
if($LaunchGame -and -not (Get-Process -Name steam -ErrorAction SilentlyContinue)) {
    throw 'Steam не запущен: игра не сможет инициализироваться (SteamAPI_Init). Запустите Steam и повторите запуск.'
}
$health = $null
try { $health = Invoke-RestMethod -Uri ('http://127.0.0.1:'+$BridgePort+'/health') -TimeoutSec 2 } catch {}
$desiredMode = 'live'
if($Mock) { $desiredMode = 'mock' }
if($health) {
    $verifiedBridge = Assert-PlayerBridge $health
    # A bridge started before an update keeps the old code in memory and rejects
    # requests from the updated game module (e.g. new save fields). Restart only
    # the verified own bridge, only while the game is closed and nothing is in flight.
    $currentBuild = [string](& node (Join-Path (Join-Path $root 'bridge') 'build-id.js'))
    if([string]$health.build -ne $currentBuild) {
        if(Get-Process -Name 'ArmaReforger*' -ErrorAction SilentlyContinue) { throw 'Мост кампании работает со старой версией кода. Закройте игру и запустите лаунчер снова: мост будет перезапущен, сохранения не затрагиваются.' }
        if([int]$health.inflight -gt 0) { throw 'Мост кампании обрабатывает запрос. Подождите несколько секунд и повторите запуск.' }
        Write-Output 'Мост кампании запущен со старой версией кода; перезапускаю его. Сохранения не затрагиваются.'
        Stop-Process -Id $verifiedBridge.ProcessId
        for($attempt=0; $attempt -lt 50 -and (Get-NetTCPConnection -LocalPort $BridgePort -State Listen -ErrorAction SilentlyContinue); $attempt++) { Start-Sleep -Milliseconds 200 }
        if(Get-NetTCPConnection -LocalPort $BridgePort -State Listen -ErrorAction SilentlyContinue) { throw 'Старый мост не освободил порт 8098.' }
        $health = $null
    }
}
if(-not $health) {
    $arguments = @(('"'+$bridge+'"'),'--port',$BridgePort,'--campaign-state-dir',('"'+$campaignSaves+'"'),'--world-state-dir',('"'+$worldSaves+'"'),'--coalition',$Coalition)
    if(-not $Mock) { $arguments += @('--live','--macs-root',('"'+$MacsRoot+'"')) }
    $bridgeProcess = Start-Process -FilePath (Get-Command node).Source -ArgumentList $arguments -WorkingDirectory $root -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $runDir 'bridge.stdout.log') -RedirectStandardError (Join-Path $runDir 'bridge.stderr.log')
    for($attempt=0;$attempt -lt 30;$attempt++) {
        Start-Sleep -Milliseconds 200
        try { $health = Invoke-RestMethod -Uri ('http://127.0.0.1:'+$BridgePort+'/health') -TimeoutSec 1; break } catch {}
        $bridgeProcess.Refresh()
        if($bridgeProcess.HasExited) { break }
    }
    if(-not $health) { throw ('Bridge failed to start. See '+(Join-Path $runDir 'bridge.stderr.log')) }
    $verifiedBridge = Assert-PlayerBridge $health
    @{pid=$bridgeProcess.Id;path=$bridge;started=(Get-Date).ToString('o')} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $runDir 'bridge-process.json') -Encoding utf8
}
$coalitionJson = @{factionKeys=$coalitionKeys} | ConvertTo-Json
[IO.File]::WriteAllText((Join-Path $playerProfileDir 'AW2038-coalition.json'), $coalitionJson, [Text.UTF8Encoding]::new($false))
Write-Output ('Мост кампании готов. Режим: '+$health.mode)
if($SaveSlot) { Write-Output ('Слот сохранений: '+$SaveSlot) }
if($health.provider) { Write-Output ('Выбранная модель: '+$health.provider.model) }
if($LaunchGame) {
    $manifest = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'asset-worlds.json') -Raw | ConvertFrom-Json
    $ids = (@($dependencyClosure.loadedIds)+@('AAF0382038000001')) -join ','
    if($Map -eq 'takistan') { $ids += ',AAF0382038000002' }
    $exe = 'D:\SteamLibrary\steamapps\common\Arma Reforger\ArmaReforgerSteamDiag.exe'
    $arguments = @('-addonsDir',('"'+$addons+'"'),'-addons',$ids,'-profile',('"'+$runDir+'"'),'-world',('"'+$manifest.maps.$Map.world+'"'),'-worldSystemsConfig','"{8DDC2A311929D52F}Configs/Systems/GameMasterSystems.conf"','-language','ru_ru','-noFocus')
    Start-Process -FilePath $exe -WorkingDirectory ([IO.Path]::GetDirectoryName($exe)) -ArgumentList $arguments -WindowStyle Hidden | Out-Null
    Write-Output 'Игра запущена. Панель кампании: /aw в игровом чате. Перейдите в окно игры, когда будете готовы.'
}
