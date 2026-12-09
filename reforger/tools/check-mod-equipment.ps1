param(
    [Parameter(Mandatory=$true)][ValidateSet('write','read')][string]$Mode,
    [Parameter(Mandatory=$true)][string]$FixtureFile,
    [Parameter(Mandatory=$true)][string]$RunDirectory,
    [int]$TimeoutSeconds = 300,
    [ValidateSet('Auto','None')][string]$CompatibilityFixes = 'Auto'
)
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$run = [IO.Path]::GetFullPath($RunDirectory)
if(-not $run.StartsWith((Join-Path $root 'runtime')+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'QA profile must be under reforger/runtime' }
$fixture = Get-Content -LiteralPath $FixtureFile -Raw | ConvertFrom-Json
if(-not $fixture.cases -or $fixture.cases.Count -gt 16) { throw 'Fixture requires 1 to 16 cases' }
$installed = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games\ArmaReforger\addons'
$roots = @(@('69A4D664A6284E06') + @($fixture.rootIds) | Select-Object -Unique)
$closureText = & node (Join-Path $PSScriptRoot 'resolve-mods.js') $installed ($roots -join ',') --compatibility $CompatibilityFixes --source --stage-source (Join-Path $run 'addons')
$closure = $closureText | ConvertFrom-Json
if($LASTEXITCODE -ne 0 -or -not $closure.ok) { throw ('Incomplete addon dependencies: '+$closureText) }
$profile = Join-Path $run 'profile'
$addons = Join-Path $run 'addons'
New-Item -ItemType Directory -Path $run,$profile,$addons -Force | Out-Null
$core = Join-Path $addons 'FracturedFrontier2038'
New-Item -ItemType Directory -Path $core -Force | Out-Null
foreach($entry in Get-ChildItem -LiteralPath (Join-Path $root 'addon') -Force) { Copy-Item -LiteralPath $entry.FullName -Destination $core -Recurse -Force }
foreach($mod in $closure.orderedAddons) {
    if($mod.sourceManaged -or $mod.official) { continue }
    $link = Join-Path $addons $mod.id
    if(Test-Path -LiteralPath $link) {
        $entry = Get-Item -LiteralPath $link
        if($entry.LinkType -ne 'Junction' -or $entry.Target -ne $mod.path) { throw ('Unexpected existing addon path: '+$link) }
    } else { New-Item -ItemType Junction -Path $link -Target $mod.path | Out-Null }
}
$utf8 = [Text.UTF8Encoding]::new($false)
[IO.File]::WriteAllText((Join-Path $run 'mod-closure.json'), ($closure|ConvertTo-Json -Depth 12),$utf8)
[IO.File]::WriteAllText((Join-Path $profile 'AW2038-mod-equipment.json'), (@{enabled=$true;mode=$Mode;cases=@($fixture.cases)}|ConvertTo-Json -Depth 12),$utf8)
foreach($name in @('AW2038-smoke.json','AW2038-feature-smoke.json','AW2038-live-smoke.json','AWC-wcs-smoke.json','AWC-storage-smoke.json')) { [IO.File]::WriteAllText((Join-Path $profile $name),'{"enabled":false}',$utf8) }
$exe = 'D:\SteamLibrary\steamapps\common\Arma Reforger\ArmaReforgerSteamDiag.exe'
$ids = (@($closure.loadedIds)+@('AAF0382038000001')) -join ','
$argsList = @('-addonsDir',('"'+$addons+'"'),'-addons',$ids,'-profile',('"'+$run+'"'),'-world','"{AAF0382038200002}Worlds/FracturedFrontier/AW_Arland.ent"','-worldSystemsConfig','"{8DDC2A311929D52F}Configs/Systems/GameMasterSystems.conf"','-language','ru_ru','-window','-noFocus','-forceUpdate','-noSound','-maxFPS','30','-noThrow','-VMErrorMode','fatal')
$started = Get-Date
$process = Start-Process -FilePath $exe -WorkingDirectory ([IO.Path]::GetDirectoryName($exe)) -ArgumentList $argsList -WindowStyle Hidden -PassThru
$result = [ordered]@{mode=$Mode;pid=$process.Id;profile=$run;fixture=[IO.Path]::GetFullPath($FixtureFile);addonIds=@($closure.loadedIds);compatibilityFixes=$CompatibilityFixes;passed=$false;errors=@()}
try {
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 2
        $log = Get-ChildItem -LiteralPath (Join-Path $run 'logs') -Filter console.log -Recurse -ErrorAction SilentlyContinue | Where-Object {$_.CreationTime -ge $started.AddSeconds(-1)} | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if($log) {
            $content = Get-Content -LiteralPath $log.FullName -Raw -Encoding utf8
            $result.log = $log.FullName
            $result.errors = @($content -split "`n" | Where-Object {$_ -match 'SCRIPT\s+\(E\)|AW2038_MOD\] FAIL|GUI\s+\(E\):.*invalid slot'})
            $result.passed = $content.Contains('[AW2038_MOD] PASS '+$Mode+':')
            if($result.errors.Count -gt 0 -or $result.passed) { break }
        }
        $process.Refresh(); if($process.HasExited) { break }
    }
} finally {
    $owned = Get-CimInstance Win32_Process -Filter ('ProcessId='+$process.Id)
    if($owned -and $owned.ExecutablePath -eq $exe -and $owned.CommandLine.Contains($run)) { Stop-Process -Id $process.Id -Force }
}
$result|ConvertTo-Json -Depth 6|Set-Content -LiteralPath (Join-Path $run ($Mode+'-result.json')) -Encoding utf8
$result|ConvertTo-Json -Depth 6
if(-not $result.passed -or $result.errors.Count -gt 0) { exit 1 }
