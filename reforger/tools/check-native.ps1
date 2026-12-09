param(
    [string]$GameDir = 'D:\SteamLibrary\steamapps\common\Arma Reforger',
    [int]$TimeoutSeconds = 45
)
$ErrorActionPreference = 'Stop'
$projectRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$profileDir = Join-Path $projectRoot ('runtime\native-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Path $profileDir -Force | Out-Null
$exe = Join-Path $GameDir 'ArmaReforgerSteamDiag.exe'
if (-not (Test-Path -LiteralPath $exe)) { throw 'Diagnostic game executable is missing' }
$lookup = Join-Path $projectRoot 'runtime\compile-addons'
New-Item -ItemType Directory -Path $lookup -Force | Out-Null
$coreLink = Join-Path $lookup 'FracturedFrontier2038'
if (-not (Test-Path -LiteralPath $coreLink)) { New-Item -ItemType Junction -Path $coreLink -Target (Join-Path $projectRoot 'addon') | Out-Null }
$reaperLink = Join-Path $lookup 'REAPER'
$reaper = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games\ArmaReforger\addons\REAPER_AiHelicopters-WCS_69A4D664A6284E06'
if (-not (Test-Path -LiteralPath $reaperLink)) { New-Item -ItemType Junction -Path $reaperLink -Target $reaper | Out-Null }
$arguments = @('-addonsDir', ('"' + $lookup + '"'), '-addons', 'AAF0382038000001', '-profile', ('"' + $profileDir + '"'), '-window', '-noFocus', '-forceUpdate', '-noSound', '-maxFPS', '15', '-noThrow', '-VMErrorMode', 'fatal')
$nativeProcess = Start-Process -FilePath $exe -WorkingDirectory $GameDir -ArgumentList $arguments -WindowStyle Hidden -PassThru
$result = [ordered]@{ pid = $nativeProcess.Id; profile = $profileDir; addonLoaded = $false; gameScriptsCompiled = $false; scriptErrors = @(); runtimeVerified = $false }
try {
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 1000
        $log = Get-ChildItem -LiteralPath $profileDir -Recurse -Filter console.log | Select-Object -First 1
        if ($log) {
            $text = Get-Content -LiteralPath $log.FullName -Raw
            $result.log = $log.FullName
            $result.addonLoaded = $text -match "gproj:.*AAF0382038000001"
            $result.gameScriptsCompiled = $text -match 'Creating game instance\(ArmaReforgerScripted\)'
            $result.scriptErrors = @($text -split "`n" | Where-Object { $_ -match 'SCRIPT\s+\(E\)|Can.t compile.*script' })
            if ($result.scriptErrors.Count -gt 0 -or $result.gameScriptsCompiled) { break }
        }
        $nativeProcess.Refresh()
        if ($nativeProcess.HasExited) { break }
    }
}
finally {
    $ownedProcess = Get-CimInstance Win32_Process -Filter ('ProcessId=' + $nativeProcess.Id)
    if ($ownedProcess -and $ownedProcess.ExecutablePath -eq $exe -and $ownedProcess.CommandLine.Contains($profileDir)) {
        Stop-Process -Id $nativeProcess.Id -Force
        Wait-Process -Id $nativeProcess.Id -Timeout 10 -ErrorAction SilentlyContinue
    }
}
$result | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $profileDir 'compile-result.json') -Encoding utf8
$result | ConvertTo-Json -Depth 4
if (-not $result.addonLoaded -or -not $result.gameScriptsCompiled -or $result.scriptErrors.Count -gt 0) { exit 1 }
