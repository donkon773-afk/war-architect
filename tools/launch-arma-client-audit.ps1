param([Parameter(Mandatory=$true)][string]$RunDirectory)
$ErrorActionPreference='Stop'
$directory=(Resolve-Path -LiteralPath $RunDirectory).Path
$allowed=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\docs\becti-integration-audit-20261024')).TrimEnd('\')+'\'
if (-not $directory.StartsWith($allowed,[StringComparison]::OrdinalIgnoreCase)) {throw 'Not an isolated audit directory'}
$state=Get-Content -LiteralPath (Join-Path $directory 'state.json') -Raw | ConvertFrom-Json
$lastSteamFile=Join-Path $directory 'steam-client-state.json'
$lastSteam=if (Test-Path -LiteralPath $lastSteamFile) {Get-Content -LiteralPath $lastSteamFile -Raw | ConvertFrom-Json} else {$null}
$running=@(Get-CimInstance Win32_Process -Filter "Name='arma3_x64.exe'")
foreach ($game in $running) {
    if (($game.ProcessId -ne $state.pid -and $game.ProcessId -ne $lastSteam.pid) -or -not $game.CommandLine -or $game.CommandLine.IndexOf($directory,[StringComparison]::OrdinalIgnoreCase) -lt 0) {throw 'Another Arma client is running'}
    Stop-Process -Id $game.ProcessId
}
$parameters=Join-Path $directory 'steam-client-params.txt'
$profile=Join-Path $directory 'profile'
$autotest=Join-Path $directory 'autotest.cfg'
$armaRoot='H:\SteamLibrary\steamapps\common\Arma 3'
$autotestRelative='@NAI\qa-ui-20261024.cfg'
$source=Join-Path (Split-Path -Parent $PSScriptRoot) ('dist\operations\'+[IO.Path]::GetFileNameWithoutExtension($state.mission))
if (-not (Test-Path -LiteralPath (Join-Path $source 'mission.sqm'))) {throw 'Private UI mission source is missing'}
$alias='WA_UI_'+(Split-Path -Leaf $directory).Replace('-','')+'.australia'
foreach ($base in @($profile,$armaRoot)) {
    $link=Join-Path $base $alias
    if (-not (Test-Path -LiteralPath $link)) {New-Item -ItemType Junction -Path $link -Target $source | Out-Null}
    elseif ((Get-Item -LiteralPath $link).Target -ne $source) {throw 'Private UI mission alias points elsewhere'}
}
$testConfig='class TestMissions {class TestCase01 {campaign="";mission="'+$alias+'";};};'
[IO.File]::WriteAllText((Join-Path $armaRoot $autotestRelative),$testConfig,[Text.UTF8Encoding]::new($false))
$text=(Get-Content -LiteralPath (Join-Path $directory 'mods.txt') -Raw)
[IO.File]::WriteAllText($parameters,$text,[Text.UTF8Encoding]::new($false))
$steam=(Get-ItemProperty -LiteralPath 'HKCU:\Software\Valve\Steam').SteamExe
$started=Get-Date
Start-Process -FilePath $steam -ArgumentList ('-applaunch 107410 -noLauncher -win64 -filePatching -noPause -noSplash -skipIntro -world=empty -window -name=WA_Audit "-profiles='+$profile+'" -autotest='+$autotestRelative+' "-par='+$parameters+'"') -WindowStyle Hidden | Out-Null
$until=(Get-Date).AddSeconds(40)
do {
    Start-Sleep -Milliseconds 500
    $game=Get-CimInstance Win32_Process -Filter "Name='arma3_x64.exe'" | Where-Object {$_.CommandLine -and $_.CommandLine.IndexOf($parameters,[StringComparison]::OrdinalIgnoreCase) -ge 0} | Select-Object -First 1
} while (-not $game -and (Get-Date) -lt $until)
if (-not $game) {throw 'Steam client audit launch did not create the expected process'}
$record=@{pid=$game.ProcessId;parameters=$parameters;profile=$profile;startedAt=(Get-Date).ToString('o')}
$record | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $directory 'steam-client-state.json') -Encoding UTF8
$record | ConvertTo-Json -Compress
