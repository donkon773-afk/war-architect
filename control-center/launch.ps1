param([Parameter(Mandatory=$true)][string]$RequestFile)
$ErrorActionPreference='Stop'
$controlPath=$PSScriptRoot
$warlordsPath=(Resolve-Path -LiteralPath (Join-Path $controlPath '..')).Path
$antistasiPath=Join-Path (Split-Path -Parent $warlordsPath) 'NeroAI_5.0-antistasi'
$requestPath=(Resolve-Path -LiteralPath $RequestFile).Path
$runtimePath=Join-Path $controlPath 'data\runtime'
if (-not $requestPath.StartsWith($runtimePath+'\',[StringComparison]::OrdinalIgnoreCase)) {throw 'Request must belong to this Control Center'}
$request=Get-Content -LiteralPath $requestPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($request.scenario -notin @('warlords','antistasi')) {throw 'Invalid scenario'}
# 30.10 (A19): the Antistasi checkout comes from the Control Center resolver; the sibling default above does not exist on this PC.
if ($request.antistasiRoot) {
    $resolvedAntistasi=[IO.Path]::GetFullPath([string]$request.antistasiRoot)
    $complete=(@('bridge\server.js','tools\antistasi-launch.json','AGENTS.md') | Where-Object {-not (Test-Path -LiteralPath (Join-Path $resolvedAntistasi $_) -PathType Leaf)}).Count -eq 0
    if ($complete) {$antistasiPath=$resolvedAntistasi}
    elseif ($request.scenario -eq 'antistasi') {throw "Antistasi project is incomplete: $resolvedAntistasi"}
} elseif ($request.scenario -eq 'antistasi') {throw 'Antistasi project root is missing from the launch request'}
$games=@(Get-Process -Name arma3_x64,arma3server_x64,arma3battleye,arma3launcher -ErrorAction SilentlyContinue)
if ($games.Count) {throw 'Arma is running. Close it yourself before updating or launching.'}
$projectPath=if ($request.scenario -eq 'warlords') {$warlordsPath} else {$antistasiPath}
$launchPath=Join-Path $projectPath ('tools\'+$request.scenario+'-launch.json')
$settings=Get-Content -LiteralPath $launchPath -Raw -Encoding UTF8 | ConvertFrom-Json
$configPath=(Resolve-Path -LiteralPath $request.configPath).Path
if (-not $configPath.StartsWith($runtimePath+'\',[StringComparison]::OrdinalIgnoreCase)) {throw 'Config must belong to this Control Center'}
$node=(Get-Command node -ErrorAction Stop).Source
$env:NEROAI3_CONFIG=$configPath
$env:NEROAI3_DISABLE_ENDPOINTS=''
$env:NEROAI3_PROFILE='control-center'
# 9.10: standard Arma AI mode — no model check and no bridge.
$vanilla=($request.scenario -eq 'warlords' -and $request.mode -eq 'vanilla')
# 11.10: tactical AI without LLM — the addon commands the bots itself; no model check, no bridge, LAMBS kept.
$tactical=($request.scenario -eq 'warlords' -and $request.mode -eq 'tactical')
# 30.10 (A19): native Antistasi Ultimate AI — no model check, no bridge, NeroAI addon not loaded.
$native=($request.scenario -eq 'antistasi' -and $request.mode -eq 'native')
# 31.10: Jev-Luna mode — its mod and bridges command the bots; NeroAI stands aside (no model check, no NeroAI bridge).
$jevluna=($request.scenario -eq 'warlords' -and $request.mode -eq 'jevluna')
$noBridge=($vanilla -or $tactical -or $native -or $jevluna)
if (-not $noBridge) {
    & $node (Join-Path $projectPath 'tools\check-brains.js') --config $configPath
    if ($LASTEXITCODE -ne 0) {throw 'Selected model failed a real completion check'}
}
$armaRoot=$settings.armaRoot
$mods=@($settings.mods)
$curatorArtifact=& $node (Join-Path $warlordsPath 'tools\build-curator-addon.js') | ConvertFrom-Json
if ($LASTEXITCODE -ne 0 -or -not $curatorArtifact.mod) {throw 'Curator support build failed'}
$mods += $curatorArtifact.mod
$flightMod=Join-Path $armaRoot '!Workshop\@NeroAI_Flight'
$flightPbo=Join-Path $flightMod 'addons\NeroFlight.pbo'
if (-not (Test-Path -LiteralPath $flightPbo -PathType Leaf)) {throw "NeroAI Flight PBO is missing: $flightPbo"}
if ($flightMod -notin $mods) {$mods += $flightMod}
if ($request.scenario -eq 'warlords') {
    $workshopRoot=(Join-Path $armaRoot '!Workshop')+'\'
    $steamAppsRoot=Split-Path -Parent (Split-Path -Parent $armaRoot)
    $numericWorkshopRoot=(Join-Path $steamAppsRoot 'workshop\content\107410')+'\'
    foreach ($extraPath in $request.extraMods) {
        $absolute=[IO.Path]::GetFullPath($extraPath)
        $isWorkshopAlias=$absolute.StartsWith($workshopRoot,[StringComparison]::OrdinalIgnoreCase)
        $isNumericWorkshopMod=$absolute.StartsWith($numericWorkshopRoot,[StringComparison]::OrdinalIgnoreCase)
        if ($isNumericWorkshopMod) {$isNumericWorkshopMod=$absolute.Substring($numericWorkshopRoot.Length) -match '^\d{3,}$'}
        if ((-not $isWorkshopAlias -and -not $isNumericWorkshopMod) -or $absolute -match '[";\r\n]') {throw 'Invalid catalog mod path'}
        if ($absolute -notin $mods) {$mods += $absolute}
    }
}
if ($jevluna) {
    # Jev-Luna mods live in the Arma folder; INIDBI2 may come from the Steam workshop content folder.
    $armaPrefix=[IO.Path]::GetFullPath($armaRoot).TrimEnd('\')+'\'
    $contentRoot=[IO.Path]::GetFullPath((Join-Path $armaRoot '..\..\workshop\content\107410'))+'\'
    foreach ($jevlunaPath in @($request.jevlunaMods)) {
        $absolute=[IO.Path]::GetFullPath($jevlunaPath)
        $allowed=$absolute.StartsWith($armaPrefix,[StringComparison]::OrdinalIgnoreCase) -or $absolute.StartsWith($contentRoot,[StringComparison]::OrdinalIgnoreCase)
        if (-not $allowed -or $absolute -match '[";\r\n]') {throw 'Invalid Jev-Luna mod path'}
        if ($absolute -notin $mods) {$mods += $absolute}
    }
    if (-not ($mods | Where-Object {(Split-Path -Leaf $_) -eq '@JevLuna_Commander'})) {throw 'Jev-Luna mod is missing from the launch request'}
}
$addonFolder=if ($request.scenario -eq 'warlords') {'@NeroAI_Warlords'} else {'@NeroAI_Antistasi'}
$addonName=if ($request.scenario -eq 'warlords') {'NeroWL.pbo'} else {'NeroAI5.pbo'}
$addonPrefix=if ($request.scenario -eq 'warlords') {'NeroWL'} else {'NeroAI5'}
$addonMod=Join-Path $armaRoot $addonFolder
if ($native) {$mods=@($mods | Where-Object {(Split-Path -Leaf $_) -ne $addonFolder})}
elseif ($addonMod -notin $mods) {$mods += $addonMod}
if ($request.ace -or $request.scenario -eq 'warlords') {
    $acePath=Join-Path $armaRoot '!Workshop\@ace'
    if ($acePath -notin $mods) {$mods += $acePath}
} else {$mods=@($mods | Where-Object {(Split-Path -Leaf $_) -ne '@ace'})}
if ($request.scenario -eq 'warlords') {
    $cbaPath=Join-Path $armaRoot '!Workshop\@CBA_A3'
    if ($cbaPath -notin $mods) {$mods += $cbaPath}
}
if ($vanilla -and -not $request.vanillaLambs) {$mods=@($mods | Where-Object {(Split-Path -Leaf $_) -ne '@LAMBS_Danger.fsm'})}
# 30.10 (A19) scenario-document-gate: an Antistasi launch must carry the ScenarioDocument the Control Center gate passed,
# and the final modline must be exactly the one that gate compiled against. Checked before any addon or mission copy.
if ($request.scenario -eq 'antistasi') {
    if (-not $request.scenarioDocument -or -not $request.scenarioDocument.id -or -not $request.scenarioDocument.revision) {throw 'Antistasi launch requires a ScenarioDocument that passed the Control Center preflight'}
    $expectedMods=@($request.expectedMods | Where-Object {$_})
    $normalizeMods={param($list) @($list | ForEach-Object {[IO.Path]::GetFullPath([string]$_).TrimEnd('\').ToLowerInvariant()} | Sort-Object)}
    $actualSet=& $normalizeMods $mods
    $expectedSet=& $normalizeMods $expectedMods
    if ($expectedSet.Count -eq 0 -or $actualSet.Count -ne $expectedSet.Count -or (Compare-Object -ReferenceObject $expectedSet -DifferenceObject $actualSet -SyncWindow 0)) {throw 'Antistasi modline differs from the ScenarioDocument preflight'}
}
# end scenario-document-gate
foreach ($modPath in $mods) {if (-not (Test-Path -LiteralPath $modPath -PathType Container)) {throw "Missing mod: $modPath"}}
if ($request.scenario -eq 'warlords') {
    $newGameJson=& $node (Join-Path $warlordsPath 'tools\prepare-new-warlords-session.js') $requestPath
    if ($LASTEXITCODE -ne 0) {throw 'Не удалось подготовить отдельную новую игру из сохранённого сценария.'}
    $newGame=$newGameJson | ConvertFrom-Json
    if (-not $newGame.newGame -or @($newGame.missionFiles).Count -eq 0) {throw 'Новая игра не содержит проверенных миссий.'}
    $request.missionFiles=@($newGame.missionFiles)
}
$addonSourceName=if ($request.scenario -eq 'warlords') {'NeroAI3'} else {'NeroAI5'}
$candidate=Join-Path $projectPath ('dist\candidate\'+$addonName)
if (-not $native) {
    & $node (Join-Path $projectPath 'tools\verify-pbo.js') $candidate (Join-Path $projectPath ('addons\'+$addonSourceName)) $addonPrefix
    if ($LASTEXITCODE -ne 0) {throw 'Candidate addon does not match source'}
    $backupPath=Join-Path $projectPath ('backups\control-center-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N').Substring(0,8))
    New-Item -ItemType Directory -Path $backupPath -Force | Out-Null
    $addonPath=Join-Path $addonMod ('addons\'+$addonName)
    New-Item -ItemType Directory -Path (Split-Path -Parent $addonPath) -Force | Out-Null
    if (Test-Path -LiteralPath $addonPath) {Copy-Item -LiteralPath $addonPath -Destination $backupPath}
    Copy-Item -LiteralPath $candidate -Destination $addonPath -Force
    Copy-Item -LiteralPath $candidate -Destination (Join-Path $projectPath ('dist\'+$addonName)) -Force
    if ((Get-FileHash -LiteralPath $candidate).Hash -ne (Get-FileHash -LiteralPath $addonPath).Hash) {throw 'Addon copy verification failed'}
}
if ($request.scenario -eq 'warlords') {
    foreach ($missionName in $request.missionFiles) {
        if ($missionName -notmatch '^[A-Za-z0-9_]+\.[A-Za-z0-9_]+\.pbo$') {throw 'Invalid mission filename'}
        $missionPbo=Get-Item -LiteralPath (Join-Path (Join-Path $runtimePath 'missions') $missionName) -ErrorAction Stop
        $targetPath=Join-Path (Join-Path $armaRoot 'MPMissions') $missionPbo.Name
        if (Test-Path -LiteralPath $targetPath) {Copy-Item -LiteralPath $targetPath -Destination $backupPath}
        Copy-Item -LiteralPath $missionPbo.FullName -Destination $targetPath -Force
        if ((Get-FileHash -LiteralPath $missionPbo.FullName).Hash -ne (Get-FileHash -LiteralPath $targetPath).Hash) {throw 'Mission copy verification failed'}
    }
    & $node (Join-Path $warlordsPath 'tools\prepare-new-warlords-session.js') --archive @($request.missionFiles)
    if ($LASTEXITCODE -ne 0) {throw 'Новая миссия установлена, но архивирование её прежних версий не завершилось. Запуск остановлен.'}
}
# Stop only known bridge processes, after the game-close gate. No queue deletion.
$bridgePaths=@((Join-Path $warlordsPath 'bridge\server.js'),(Join-Path $antistasiPath 'bridge\server.js'))
foreach ($processInfo in Get-CimInstance Win32_Process -Filter "Name='node.exe'") {
    if ($processInfo.CommandLine) {
        foreach ($knownPath in $bridgePaths) {
            if ($processInfo.CommandLine.Replace('/','\').IndexOf($knownPath,[StringComparison]::OrdinalIgnoreCase) -ge 0) {Stop-Process -Id $processInfo.ProcessId -ErrorAction Stop; break}
        }
    }
}
$logPath=Join-Path $controlPath 'logs'
New-Item -ItemType Directory -Path $logPath -Force | Out-Null
$env:NEROAI_LOG_FILE=Join-Path $logPath ($request.scenario+'-bridge.log')
$bridgePid=$null
if (-not $noBridge) {
    $bridgePath=Join-Path $projectPath 'bridge\server.js'
    $stamp=Get-Date -Format 'yyyyMMdd-HHmmss'
    $bridge=Start-Process -FilePath $node -ArgumentList ('"'+$bridgePath+'" --debug') -WorkingDirectory $projectPath -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $logPath "bridge-$stamp.stdout.log") -RedirectStandardError (Join-Path $logPath "bridge-$stamp.stderr.log")
    Start-Sleep -Seconds 2
    $bridge.Refresh()
    if ($bridge.HasExited) {throw 'Bridge exited during startup'}
    $bridgePid=$bridge.Id
}
$steamSettings=Get-ItemProperty -LiteralPath 'HKCU:\Software\Valve\Steam' -ErrorAction Stop
$steamPath=$steamSettings.SteamExe
if (-not (Test-Path -LiteralPath $steamPath)) {throw 'Steam executable missing'}
$argsList=@('-applaunch','107410','-noLauncher','-useBE','-win64','-noSplash','-skipIntro','-world=empty',('-name='+$request.profile),('-mod='+($mods -join ';')))
foreach ($argument in $argsList) {if ($argument -match '["\r\n]' -or $argument.EndsWith('\')) {throw 'Invalid game launch argument'}}
$quoted=($argsList | ForEach-Object {'"'+$_+'"'}) -join ' '
if ($quoted.Length -gt 30000) {throw 'Mod list is too long'}
Start-Process -FilePath $steamPath -ArgumentList $quoted -WorkingDirectory (Split-Path -Parent $steamPath) -WindowStyle Normal | Out-Null
@{scenario=$request.scenario;mode=$request.mode;profile=$request.profile;modCount=$mods.Count;bridgePid=$bridgePid;standardAI=$vanilla;tacticalAI=$tactical;nativeAI=$native;jevlunaAI=$jevluna;timestamp=(Get-Date).ToString('o')} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $logPath 'last-launch.json') -Encoding UTF8
