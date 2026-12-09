param([Parameter(Mandatory=$true)][string]$RequestFile)
# Antistasi Architect (AWX): install the generated mission and the AWX mod into
# Arma, check the mod list and start the game through Steam. Refuses while Arma runs.
$ErrorActionPreference='Stop'
$request=Get-Content -LiteralPath $RequestFile -Raw | ConvertFrom-Json
$games=@(Get-Process -Name arma3_x64,arma3server_x64,arma3battleye,arma3launcher -ErrorAction SilentlyContinue)
if ($games.Count) {throw 'Arma is already running. Close it first; nothing was installed.'}
$armaRoot=[IO.Path]::GetFullPath($request.armaRoot)
if (-not (Test-Path -LiteralPath (Join-Path $armaRoot 'arma3_x64.exe'))) {throw "Arma 3 not found: $armaRoot"}
if ($request.modName -ne '@WarArchitect_AWX') {throw 'Unexpected mod name'}

function Copy-Verified([string]$from,[string]$to,[string]$hash) {
    if ((Get-FileHash -LiteralPath $from -Algorithm SHA256).Hash -ne $hash.ToUpper()) {throw "Source changed since build: $from"}
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $to) | Out-Null
    Copy-Item -LiteralPath $from -Destination $to -Force
    if ((Get-FileHash -LiteralPath $to -Algorithm SHA256).Hash -ne $hash.ToUpper()) {throw "Copy verification failed: $to"}
}

$missionName=Split-Path -Leaf $request.missionPbo
if ($missionName -notmatch '^WA_AWX_[a-z0-9]+\.[A-Za-z0-9_]+\.pbo$') {throw 'Invalid mission filename'}
Copy-Verified $request.missionPbo (Join-Path (Join-Path $armaRoot 'MPMissions') $missionName) $request.missionSha256
$modTarget=Join-Path $armaRoot $request.modName
Copy-Verified $request.modPbo (Join-Path $modTarget 'addons\awx_core.pbo') $request.modSha256
$modCpp=Join-Path $request.modDir 'mod.cpp'
if (Test-Path -LiteralPath $modCpp) {Copy-Item -LiteralPath $modCpp -Destination (Join-Path $modTarget 'mod.cpp') -Force}

$mods=@($request.mods)
foreach ($m in $mods) {
    if ($m -match '["\r\n;]') {throw "Invalid mod path: $m"}
    if (-not (Test-Path -LiteralPath $m -PathType Container)) {throw "Missing mod: $m"}
}
$steamPath=(Get-ItemProperty -LiteralPath 'HKCU:\Software\Valve\Steam' -ErrorAction Stop).SteamExe
if (-not (Test-Path -LiteralPath $steamPath)) {throw 'Steam executable missing'}
$argsList=@('-applaunch','107410','-noLauncher','-useBE','-win64','-noSplash','-skipIntro','-world=empty',('-name='+$request.profile),('-mod='+($mods -join ';')))
foreach ($argument in $argsList) {if ($argument -match '["\r\n]' -or $argument.EndsWith('\')) {throw 'Invalid game launch argument'}}
$quoted=($argsList | ForEach-Object {'"'+$_+'"'}) -join ' '
if ($quoted.Length -gt 30000) {throw 'Mod list is too long'}
Start-Process -FilePath $steamPath -ArgumentList $quoted -WorkingDirectory (Split-Path -Parent $steamPath) -WindowStyle Normal | Out-Null
Write-Output ("launched mission=$missionName mods=" + $mods.Count)
