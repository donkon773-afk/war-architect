param([Parameter(Mandatory=$true)][string]$RequestFile)
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[System.Text.UTF8Encoding]::new($false)
$OutputEncoding=[Console]::OutputEncoding
if (@(Get-Process -Name arma3_x64,arma3server_x64,arma3battleye -ErrorAction SilentlyContinue).Count -gt 0) {throw 'Arma уже открыта. Закройте её сами перед запуском операции с нужными модами.'}
if (@(Get-Process -Name arma3launcher -ErrorAction SilentlyContinue).Count -gt 0) {throw 'Открыт лаунчер Arma. Закройте его и повторите запуск операции.'}
$request=Get-Content -LiteralPath $RequestFile -Raw -Encoding UTF8 | ConvertFrom-Json
$armaRoot='H:\SteamLibrary\steamapps\common\Arma 3'
$resolvedRoot=[IO.Path]::GetFullPath($armaRoot).TrimEnd('\')+'\'
$steamAppsRoot=[IO.Path]::GetFullPath((Split-Path -Parent (Split-Path -Parent $armaRoot)))
$resolvedWorkshopRoot=[IO.Path]::GetFullPath((Join-Path $steamAppsRoot 'workshop\content\107410')).TrimEnd('\')+'\'
function Get-NormalizedModPath([string]$Value) { return [IO.Path]::GetFullPath($Value).TrimEnd('\').ToLowerInvariant() }
$strategicRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\dist\strategic-compat\@NeroAI_Strategic'))
$strategicCandidatesRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\dist\strategic-candidates'))
$airDefenseRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\dist\air-defense-candidates'))
$missileProfilesRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\dist\missile-profile-candidates'))
$flightRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\dist\flight-candidates'))
$curatorRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\dist\curator-candidates'))
$mig31kRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\dist\mig31k-candidates'))
$modList=[System.Collections.Generic.List[string]]::new()
$modIdentities=[System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
if ($null -eq $request.mods -or $request.mods -isnot [array]) {throw 'В заявке нет корректного списка модов.'}
foreach ($modPath in $request.mods) {
    $resolvedMod=[IO.Path]::GetFullPath([string]$modPath)
    $trimmedMod=$resolvedMod.TrimEnd('\')
    $workshopRelative=if ($trimmedMod.StartsWith($resolvedWorkshopRoot,[StringComparison]::OrdinalIgnoreCase)) {$trimmedMod.Substring($resolvedWorkshopRoot.Length)} else {''}
    $isWorkshopMod=$workshopRelative -cmatch '^\d{5,20}$'
    $isStrategic=$resolvedMod.TrimEnd('\').Equals($strategicRoot.TrimEnd('\'),[StringComparison]::OrdinalIgnoreCase)
    $isStrategic=$isStrategic -or ([IO.Path]::GetDirectoryName($resolvedMod.TrimEnd('\')).Equals($strategicCandidatesRoot,[StringComparison]::OrdinalIgnoreCase) -and [IO.Path]::GetFileName($resolvedMod.TrimEnd('\')) -cmatch '^@NeroAI_Strategic_[a-f0-9]{12}$')
    $isAirDefense=([IO.Path]::GetDirectoryName($resolvedMod.TrimEnd('\')).Equals($airDefenseRoot,[StringComparison]::OrdinalIgnoreCase) -and [IO.Path]::GetFileName($resolvedMod.TrimEnd('\')) -cmatch '^@NeroAI_AirDefense_[a-f0-9]{12}$')
    $isMissileProfiles=([IO.Path]::GetDirectoryName($resolvedMod.TrimEnd('\')).Equals($missileProfilesRoot,[StringComparison]::OrdinalIgnoreCase) -and [IO.Path]::GetFileName($resolvedMod.TrimEnd('\')) -cmatch '^@NeroAI_Missiles_[a-f0-9]{12}$')
    $isFlight=([IO.Path]::GetDirectoryName($resolvedMod.TrimEnd('\')).Equals($flightRoot,[StringComparison]::OrdinalIgnoreCase) -and [IO.Path]::GetFileName($resolvedMod.TrimEnd('\')) -cmatch '^@NeroAI_Flight_[a-f0-9]{12}$')
    $isCurator=([IO.Path]::GetDirectoryName($trimmedMod).Equals($curatorRoot,[StringComparison]::OrdinalIgnoreCase) -and [IO.Path]::GetFileName($trimmedMod) -cmatch '^@NeroAI_Curator_[a-f0-9]{12}$')
    $isMiG31K=([IO.Path]::GetDirectoryName($trimmedMod).Equals($mig31kRoot,[StringComparison]::OrdinalIgnoreCase) -and [IO.Path]::GetFileName($trimmedMod) -cmatch '^@WarArchitect_MiG31K_[a-f0-9]{12}$')
    if ((-not $trimmedMod.StartsWith($resolvedRoot,[StringComparison]::OrdinalIgnoreCase) -and -not $isWorkshopMod -and -not $isStrategic -and -not $isAirDefense -and -not $isMissileProfiles -and -not $isFlight -and -not $isCurator -and -not $isMiG31K) -or $resolvedMod.Contains(';') -or $resolvedMod.Contains('"')) {throw "Недопустимый путь мода операции: $resolvedMod"}
    if (-not $modIdentities.Add((Get-NormalizedModPath $resolvedMod))) {continue}
    if (-not (Test-Path -LiteralPath $resolvedMod -PathType Container)) {throw "Недоступна папка мода операции: $resolvedMod"}
    if ($isWorkshopMod -and -not (Test-Path -LiteralPath (Join-Path $resolvedMod 'addons') -PathType Container)) {throw "В папке Workshop нет addons: $resolvedMod"}
    if ($isStrategic -and -not (Test-Path -LiteralPath (Join-Path $resolvedMod 'addons\NeroStrategic.pbo') -PathType Leaf)) {throw "Не найден дополнительный мод NeroAI Strategic: $resolvedMod"}
    if ($isAirDefense -and -not (Test-Path -LiteralPath (Join-Path $resolvedMod 'addons\NeroAirDefense.pbo') -PathType Leaf)) {throw "Не найден дополнительный мод сети ПВО: $resolvedMod"}
    if ($isMissileProfiles -and -not (Test-Path -LiteralPath (Join-Path $resolvedMod 'addons\NeroMissileProfiles.pbo') -PathType Leaf)) {throw "Не найден дополнительный мод ракет: $resolvedMod"}
    if ($isFlight -and -not (Test-Path -LiteralPath (Join-Path $resolvedMod 'addons\NeroFlight.pbo') -PathType Leaf)) {throw "Не найден дополнительный мод полётной модели: $resolvedMod"}
    if ($isCurator -and -not (Test-Path -LiteralPath (Join-Path $resolvedMod 'addons\NeroCurator.pbo') -PathType Leaf)) {throw "Не найден мод редактирования Zeus: $resolvedMod"}
    if ($isMiG31K -and -not (Test-Path -LiteralPath (Join-Path $resolvedMod 'addons\WarArchitectMiG31K.pbo') -PathType Leaf)) {throw "Не найден мод МиГ-31К: $resolvedMod"}
    $modList.Add($resolvedMod)
}
$flightMod=[IO.Path]::GetFullPath((Join-Path $armaRoot '!Workshop\@NeroAI_Flight'))
$flightPbo=Join-Path $flightMod 'addons\NeroFlight.pbo'
if (-not (Test-Path -LiteralPath $flightPbo -PathType Leaf)) {throw "Не установлен общий мод NeroAI Flight: $flightPbo"}
$flightProviders=[System.Collections.Generic.List[string]]::new()
foreach ($loadedMod in $modList) {
    if (Test-Path -LiteralPath (Join-Path $loadedMod 'addons\NeroFlight.pbo') -PathType Leaf) {$flightProviders.Add($loadedMod)}
}
if ($flightProviders.Count -eq 0) {
    $flightIdentity=Get-NormalizedModPath $flightMod
    if ($modIdentities.Add($flightIdentity)) {$modList.Add($flightMod)}
} elseif ($flightProviders.Count -gt 1) {
    $providerHashes=@($flightProviders | ForEach-Object {(Get-FileHash -LiteralPath (Join-Path $_ 'addons\NeroFlight.pbo') -Algorithm SHA256).Hash} | Select-Object -Unique)
    if ($providerHashes.Count -gt 1) {throw 'В операции выбраны разные версии NeroFlight.pbo. Оставьте одну версию полётного мода.'}
    $sharedIdentity=Get-NormalizedModPath $flightMod
    $sharedProviders=@($flightProviders | Where-Object {(Get-NormalizedModPath $_) -eq $sharedIdentity})
    $candidateProviders=@($flightProviders | Where-Object {
        $providerPath=$_.TrimEnd('\')
        [IO.Path]::GetDirectoryName($providerPath).Equals($flightRoot,[StringComparison]::OrdinalIgnoreCase) -and [IO.Path]::GetFileName($providerPath) -cmatch '^@NeroAI_Flight_[a-f0-9]{12}$'
    })
    $otherProviders=@($flightProviders | Where-Object {
        $identity=Get-NormalizedModPath $_
        $providerPath=$_.TrimEnd('\')
        $isCandidate=[IO.Path]::GetDirectoryName($providerPath).Equals($flightRoot,[StringComparison]::OrdinalIgnoreCase) -and [IO.Path]::GetFileName($providerPath) -cmatch '^@NeroAI_Flight_[a-f0-9]{12}$'
        $identity -ne $sharedIdentity -and -not $isCandidate
    })
    if ($otherProviders.Count -gt 1) {throw 'Несколько модов содержат NeroFlight.pbo. Уберите дубли из набора операции.'}
    $preferredProvider=if ($otherProviders.Count -eq 1) {$otherProviders[0]} elseif ($sharedProviders.Count -eq 1) {$sharedProviders[0]} else {$candidateProviders[0]}
    $preferredIdentity=Get-NormalizedModPath $preferredProvider
    foreach ($provider in $flightProviders) {
        if ((Get-NormalizedModPath $provider) -eq $preferredIdentity) {continue}
        $modList.Remove($provider) | Out-Null
        $modIdentities.Remove((Get-NormalizedModPath $provider)) | Out-Null
    }
}
foreach ($requiredName in @('@ace','@CBA_A3')) {
    $requiredPath=[IO.Path]::GetFullPath((Join-Path $armaRoot ('!Workshop\'+$requiredName)))
    if (-not $modIdentities.Contains((Get-NormalizedModPath $requiredPath))) {throw "Не подключён обязательный мод $requiredName. Пересоберите миссию."}
}
foreach ($required in $request.requiredMods) {
    if (-not $modIdentities.Contains((Get-NormalizedModPath ([string]$required.path)))) {throw "Не подключён обязательный мод $($required.label)."}
    foreach ($requiredFile in $required.files) {if (-not (Test-Path -LiteralPath (Join-Path $required.path ('addons\'+$requiredFile)) -PathType Leaf)) {throw "Неполный обязательный мод $($required.label): $requiredFile"}}
}
$steam=(Get-ItemProperty -LiteralPath 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamExe
if (-not $steam -or -not (Test-Path -LiteralPath $steam)) {$steam='C:\Program Files (x86)\Steam\steam.exe'}
if (-not (Test-Path -LiteralPath $steam)) {throw 'Steam не найден.'}
# NeroAI BECTI (DevMode, opt-in): restart only our own becti-server.js and point it at the db folder of the
# INIDBI2 copy this launch loads, so the game and the bridge always share one transport folder.
$neroBectiPid=$null
if ($request.neroBecti -eq $true) {
    $projectRoot=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
    $bridgeScript=Join-Path $projectRoot 'bridge\becti-server.js'
    if (-not (Test-Path -LiteralPath (Join-Path $projectRoot 'bridge\neroai3.config.json') -PathType Leaf)) {throw 'NeroAI BECTI включён, но нет bridge\neroai3.config.json. Укажите модель и ключ или выключите NeroAI BECTI в DevMode.'}
    $inidbi=@($modList | Where-Object {Test-Path -LiteralPath (Join-Path $_ 'addons\inidbi2.pbo') -PathType Leaf}) | Select-Object -First 1
    if (-not $inidbi) {throw 'NeroAI BECTI включён, но в наборе модов нет INIDBI2. Пересоберите миссию.'}
    foreach ($processInfo in @(Get-CimInstance Win32_Process -Filter "Name='node.exe'")) {
        if ($processInfo.CommandLine -and $processInfo.CommandLine.Replace('/','\').IndexOf($bridgeScript,[StringComparison]::OrdinalIgnoreCase) -ge 0) {Stop-Process -Id $processInfo.ProcessId -ErrorAction Stop}
    }
    $logRoot=Join-Path $PSScriptRoot 'logs'
    New-Item -ItemType Directory -Path $logRoot -Force | Out-Null
    $stamp=Get-Date -Format 'yyyyMMdd-HHmmss'
    $env:NEROAI_BECTI_INI_FOLDER=Join-Path $inidbi 'db'
    $neroBecti=Start-Process -FilePath (Get-Command node -ErrorAction Stop).Source -ArgumentList ('"'+$bridgeScript+'"') -WorkingDirectory $projectRoot -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $logRoot "nero-becti-$stamp.stdout.log") -RedirectStandardError (Join-Path $logRoot "nero-becti-$stamp.stderr.log")
    Start-Sleep -Seconds 2
    $neroBecti.Refresh()
    if ($neroBecti.HasExited) {throw "Мост NeroAI BECTI завершился при старте. Журнал: $(Join-Path $logRoot "nero-becti-$stamp.stderr.log")"}
    $neroBectiPid=$neroBecti.Id
}
$parameterFile=Join-Path (Split-Path -Parent ([IO.Path]::GetFullPath($RequestFile))) ('operations-parameters-'+[Guid]::NewGuid().ToString('N')+'.txt')
# A large workshop profile can exceed the engine's startup-parameter line size.
# Keep the real mod directories intact and give Arma short, stable junction paths
# under its root. The .txt parameter file still contains one supported -mod line.
$aliasMarker='.neroai-operation-mod-aliases'
$aliasMarkerValue='NeroAI-Control-Center operation mod aliases v1'
$aliasRoots=@('@NAI');for($i=2;$i -le 99;$i++){$aliasRoots+=('@N'+$i)}
$aliasRoot=$null
foreach($aliasName in $aliasRoots){
    $candidateRoot=Join-Path $armaRoot $aliasName
    if (-not (Test-Path -LiteralPath $candidateRoot)) {
        New-Item -ItemType Directory -Path $candidateRoot -ErrorAction Stop | Out-Null
        [IO.File]::WriteAllText((Join-Path $candidateRoot $aliasMarker),$aliasMarkerValue,[Text.UTF8Encoding]::new($false))
        $aliasRoot=$candidateRoot;break
    }
    $candidateMarker=Join-Path $candidateRoot $aliasMarker
    if ((Test-Path -LiteralPath $candidateMarker -PathType Leaf) -and ([IO.File]::ReadAllText($candidateMarker) -eq $aliasMarkerValue)) {$aliasRoot=$candidateRoot;break}
}
if (-not $aliasRoot) {throw 'Не удалось выбрать свободную папку NeroAI для коротких путей модов.'}
$parameterMods=[System.Collections.Generic.List[string]]::new()
$sha256=[Security.Cryptography.SHA256]::Create()
try {
    foreach($resolvedMod in $modList){
        $identity=Get-NormalizedModPath $resolvedMod
        $digest=([BitConverter]::ToString($sha256.ComputeHash([Text.Encoding]::UTF8.GetBytes($identity)))).Replace('-','').ToLowerInvariant()
        $aliasReady=$false
        foreach($length in @(10,16,24,32,64)){
            $aliasName='m'+$digest.Substring(0,$length)
            $aliasPath=Join-Path $aliasRoot $aliasName
            $aliasRelative=Join-Path ([IO.Path]::GetFileName($aliasRoot)) $aliasName
            if (Test-Path -LiteralPath $aliasPath) {
                $item=Get-Item -LiteralPath $aliasPath -Force
                $linkTarget=if($item.Target -is [array]){[string]$item.Target[0]}else{[string]$item.Target}
                $isExpectedJunction=(($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) -and $item.LinkType -eq 'Junction' -and $linkTarget -and ((Get-NormalizedModPath $linkTarget) -eq $identity)
                if ($isExpectedJunction) {$parameterMods.Add($aliasRelative);$aliasReady=$true;break}
                continue
            }
            New-Item -ItemType Junction -Path $aliasPath -Target $resolvedMod -ErrorAction Stop | Out-Null
            $item=Get-Item -LiteralPath $aliasPath -Force
            $linkTarget=if($item.Target -is [array]){[string]$item.Target[0]}else{[string]$item.Target}
            if ((($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -eq 0) -or $item.LinkType -ne 'Junction' -or -not $linkTarget -or (Get-NormalizedModPath $linkTarget) -ne $identity) {throw "Не удалось проверить короткий путь мода: $aliasRelative"}
            $parameterMods.Add($aliasRelative);$aliasReady=$true;break
        }
        if (-not $aliasReady) {throw "Не удалось создать короткий путь для мода: $resolvedMod"}
    }
} finally {$sha256.Dispose()}
$parameterText="-skipIntro`r`n-noSplash`r`n-world=empty`r`n-mod=`""+($parameterMods -join ';')+"`"`r`n"
[IO.File]::WriteAllText($parameterFile,$parameterText,[Text.UTF8Encoding]::new($false))
$arguments='-applaunch 107410 -noLauncher -win64 -useBE "-par='+$parameterFile+'"'
$launchStarted=(Get-Date).ToUniversalTime()
Start-Process -FilePath $steam -ArgumentList $arguments -WindowStyle Hidden | Out-Null
$launchDeadline=$launchStarted.AddSeconds(90)
do {
    Start-Sleep -Milliseconds 400
    $game=Get-CimInstance Win32_Process -Filter "Name='arma3_x64.exe'" | Select-Object -First 1
    if ($game) {
        $verifiedBy=$null
        if (-not [string]::IsNullOrWhiteSpace([string]$game.CommandLine)) {
            if ($game.CommandLine.IndexOf($parameterFile,[StringComparison]::OrdinalIgnoreCase) -ge 0) {$verifiedBy='parameterFile'}
            else {
                foreach ($expectedMod in $parameterMods) {if ($game.CommandLine.IndexOf($expectedMod,[StringComparison]::OrdinalIgnoreCase) -lt 0) {throw 'Arma запущена с другим набором модов. Проверьте параметры запуска в Steam.'}}
                $verifiedBy='commandLineModAliases'
            }
        } else {
            $report=Get-ChildItem -LiteralPath (Join-Path $env:LOCALAPPDATA 'Arma 3') -Filter 'Arma3_x64_*.rpt' -File -ErrorAction SilentlyContinue | Where-Object {$_.CreationTimeUtc -ge $launchStarted} | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
            if ($report) {
                $header=(Get-Content -LiteralPath $report.FullName -TotalCount 4 -Encoding UTF8 -ErrorAction SilentlyContinue) -join "`n"
                if ($header.IndexOf($parameterFile,[StringComparison]::OrdinalIgnoreCase) -ge 0 -and $header.IndexOf((Join-Path $armaRoot 'arma3_x64.exe'),[StringComparison]::OrdinalIgnoreCase) -ge 0) {$verifiedBy='freshReport'}
            }
        }
        if ($verifiedBy) {
            @{launched=$true;pid=$game.ProcessId;title=$request.title;mods=$modList.Count;verification=$verifiedBy;parameters=$parameterFile;neroBectiPid=$neroBectiPid} | ConvertTo-Json -Compress | Write-Output
            exit 0
        }
    }
} while ((Get-Date).ToUniversalTime() -lt $launchDeadline)
if (@(Get-Process -Name arma3launcher -ErrorAction SilentlyContinue).Count -gt 0) {throw 'Steam открыл лаунчер вместо игры. Закройте лаунчер и проверьте параметры запуска Steam.'}
if ($game) {throw 'Arma запущена, но её набор модов не удалось подтвердить по процессу или свежему журналу. Не запускайте вторую копию; проверьте текущее окно игры.'}
throw 'Steam получил запрос, но процесс Arma не появился за 90 секунд. Проверьте окно Steam и сообщение BattlEye.'
