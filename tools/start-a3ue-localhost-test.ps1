[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$ArmaClientExe,
    [Parameter(Mandatory = $true)][string]$CbaModDirectory,
    [Parameter(Mandatory = $true)][string]$InidbiModDirectory,
    [Parameter(Mandatory = $true)][string]$AntistasiUltimateDirectory,
    [Parameter(Mandatory = $true)][string]$CandidateModDirectory,
    [Parameter(Mandatory = $true)][string]$CandidateManifest,
    [string]$SessionRoot = '',
    [ValidateRange(1, 60)][int]$MissionStartupTimeoutMinutes = 20,
    [switch]$Launch,
    [switch]$WaitForExit
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$requiredPbos = @('wa_a3ue_ai.pbo', 'wa_a3ue_air.pbo', 'wa_a3ue_fires.pbo', 'wa_a3ue_integration.pbo')
. (Join-Path $PSScriptRoot 'a3ue-localhost-session-contract.ps1')

function Get-FullPath([string]$Value, [string]$Label) {
    if ([string]::IsNullOrWhiteSpace($Value) -or $Value -match '[";\r\n]') { throw "$Label is empty or contains an unsafe path character." }
    return [IO.Path]::GetFullPath($Value).TrimEnd([char[]]@([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar))
}

function Get-TreeDigest([string]$Root, [switch]$ExcludeDb) {
    $rootPath = Get-FullPath $Root 'Tree root'
    $rows = [Collections.Generic.List[string]]::new()
    foreach ($file in Get-ChildItem -LiteralPath $rootPath -File -Recurse -Force) {
        $relative = [IO.Path]::GetRelativePath($rootPath, $file.FullName).Replace('\', '/')
        if ($ExcludeDb -and $relative -match '^(?i:db)/') { continue }
        $hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        $rows.Add("$relative|$hash")
    }
    return @($rows | Sort-Object -CaseSensitive)
}

function Save-JsonAtomic($Object, [string]$Path) {
    $tempPath = "$Path.tmp"
    $Object | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $tempPath -Encoding UTF8
    Move-Item -LiteralPath $tempPath -Destination $Path -Force
}

function Quote-Arg([string]$Value) {
    if ($Value -notmatch '[\s"]') { return $Value }
    $builder = [Text.StringBuilder]::new(); [void]$builder.Append('"'); $slashes = 0
    foreach ($character in $Value.ToCharArray()) {
        if ($character -eq '\') { $slashes++; continue }
        if ($character -eq '"') { [void]$builder.Append(('\' * (2 * $slashes + 1))); [void]$builder.Append('"'); $slashes = 0; continue }
        if ($slashes -gt 0) { [void]$builder.Append(('\' * $slashes)); $slashes = 0 }
        [void]$builder.Append($character)
    }
    if ($slashes -gt 0) { [void]$builder.Append(('\' * (2 * $slashes))) }
    [void]$builder.Append('"'); return $builder.ToString()
}

function Get-ClientIdentity([int]$ProcessId, [string]$ExePath, [string]$ProfileRoot, [string]$SessionMarker) {
    $process = Get-CimInstance Win32_Process -Filter "ProcessId=$ProcessId" -ErrorAction SilentlyContinue
    if (-not $process -or [IO.Path]::GetFullPath([string]$process.ExecutablePath) -ne $ExePath) { return $null }
    if ([string]$process.CommandLine -notlike "*$SessionMarker*" -or [string]$process.CommandLine -notlike "*-profiles=$ProfileRoot*") { return $null }
    return $process
}

function Assert-DisjointTemp([string]$Path, [string]$ForbiddenRoot) {
    $a = $Path.TrimEnd('\'); $b = $ForbiddenRoot.TrimEnd('\')
    if ($a.Equals($b, [StringComparison]::OrdinalIgnoreCase) -or $a.StartsWith($b + '\', [StringComparison]::OrdinalIgnoreCase) -or $b.StartsWith($a + '\', [StringComparison]::OrdinalIgnoreCase)) {
        throw "Session output must be separate from the protected source tree: $ForbiddenRoot"
    }
}

$sessionId = [guid]::NewGuid().ToString('N')
$client = $null
$manifestPath = $null
$manifest = $null

try {
    $clientExe = Get-FullPath $ArmaClientExe 'Arma client executable'
    $cba = Get-FullPath $CbaModDirectory 'CBA mod directory'
    $inidbi = Get-FullPath $InidbiModDirectory 'INIDBI2 mod directory'
    $au = Get-FullPath $AntistasiUltimateDirectory 'Antistasi Ultimate mod directory'
    $candidate = Get-FullPath $CandidateModDirectory 'Candidate directory'
    $candidateReport = Get-FullPath $CandidateManifest 'Candidate manifest'
    if ([IO.Path]::GetFileName($clientExe) -ne 'arma3_x64.exe' -or -not (Test-Path -LiteralPath $clientExe -PathType Leaf)) { throw 'ArmaClientExe must be an existing arma3_x64.exe.' }
    foreach ($path in @($cba, $inidbi, $au, $candidate)) { if (-not (Test-Path -LiteralPath $path -PathType Container)) { throw "Required mod directory is missing: $path" } }
    if ((Split-Path -Leaf $au) -ne '3020755032' -or (Split-Path -Leaf (Split-Path -Parent $au)) -ne '107410') { throw 'AntistasiUltimateDirectory must be Workshop item 3020755032 under content\107410.' }
    $candidateLeaf = Split-Path -Leaf $candidate
    if ($candidateLeaf -notmatch '^a3ue-extender-candidate-.*-r\d+$') { throw 'CandidateModDirectory must point to a named extender candidate build.' }
    if (-not (Test-Path -LiteralPath (Join-Path $candidate 'addons') -PathType Container)) { throw 'Candidate has no addons directory.' }
    if (-not (Test-Path -LiteralPath $candidateReport -PathType Leaf)) { throw 'CandidateManifest does not exist.' }

    $report = Get-Content -LiteralPath $candidateReport -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($report.verified -ne $true -or -not $report.candidateBuild.files) { throw 'Candidate manifest must be a verified preflight report.' }
    $repoRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
    $expectedCandidate = [IO.Path]::GetRelativePath($repoRoot, $candidate).Replace('\', '/')
    if ([string]$report.candidate -cne $expectedCandidate) { throw 'Candidate manifest names a different candidate directory.' }
    $node = Get-Command node -ErrorAction Stop
    $verifier = Join-Path $PSScriptRoot 'verify-a3ue-candidate.js'
    $verifyOutput = & $node.Source $verifier $candidate 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Fresh candidate verification failed: $($verifyOutput -join [Environment]::NewLine)" }
    $freshReport = ($verifyOutput -join [Environment]::NewLine) | ConvertFrom-Json
    if ($freshReport.verified -ne $true) { throw 'Fresh candidate verification returned verified=false.' }
    $candidateHashes = [ordered]@{}
    foreach ($name in $requiredPbos) {
        $pbo = Join-Path (Join-Path $candidate 'addons') $name
        $candidateFileEntry = $report.candidateBuild.files.PSObject.Properties[$name].Value
        if (-not (Test-Path -LiteralPath $pbo -PathType Leaf) -or -not $candidateFileEntry.sha256) { throw "Candidate or manifest is missing $name." }
        $actual = (Get-FileHash -LiteralPath $pbo -Algorithm SHA256).Hash.ToLowerInvariant()
        $expected = ([string]$candidateFileEntry.sha256).ToLowerInvariant()
        if ($actual -ne $expected) { throw "Candidate hash mismatch for $name." }
        $candidateHashes[$name] = $actual
    }
    $pboNames = @(Get-ChildItem -LiteralPath (Join-Path $candidate 'addons') -File -Filter '*.pbo' | ForEach-Object Name | Sort-Object)
    if (Compare-Object ($requiredPbos | Sort-Object) $pboNames) { throw 'Candidate must contain exactly the four verified extender PBOs.' }

    $armaRoot = Split-Path -Parent $clientExe
    $workshopRoot = [IO.Path]::GetFullPath((Join-Path (Split-Path -Parent $au) '..'))
    if ([string]::IsNullOrWhiteSpace($SessionRoot)) { $SessionRoot = Join-Path ([IO.Path]::GetTempPath()) "WA_A3UE_localhost_$sessionId" }
    $sessionRootPath = Get-FullPath $SessionRoot 'SessionRoot'
    Assert-DisjointTemp $sessionRootPath $armaRoot
    Assert-DisjointTemp $sessionRootPath $workshopRoot
    Assert-DisjointTemp $sessionRootPath $candidate
    if (Test-Path -LiteralPath $sessionRootPath) { throw "Refusing to reuse session output directory: $sessionRootPath" }

    $profileRoot = Join-Path $sessionRootPath 'profile'
    $isolatedInidbi = Join-Path $sessionRootPath 'inidbi2'
    $iniFolder = Join-Path $isolatedInidbi 'db'
    New-Item -ItemType Directory -Path $profileRoot, $isolatedInidbi, $iniFolder -Force | Out-Null
    $sourceTreeBefore = Get-TreeDigest $inidbi -ExcludeDb
    foreach ($sourceItem in Get-ChildItem -LiteralPath $inidbi -Force) {
        if ($sourceItem.Name -ieq 'db') { continue }
        Copy-Item -LiteralPath $sourceItem.FullName -Destination $isolatedInidbi -Recurse -Force
    }
    $sourceTreeAfter = Get-TreeDigest $inidbi -ExcludeDb
    if (@(Compare-Object $sourceTreeBefore $sourceTreeAfter -SyncWindow 0).Count -gt 0) { throw 'INIDBI2 source changed while making the isolated test copy.' }
    $copyTree = Get-TreeDigest $isolatedInidbi -ExcludeDb
    if (@(Compare-Object $sourceTreeBefore $copyTree -SyncWindow 0).Count -gt 0) { throw 'Temporary INIDBI2 runtime files do not match Workshop source files.' }
    if ((@(Get-ChildItem -LiteralPath $iniFolder -Force)).Count -ne 0) { throw 'Temporary INIDBI2 db folder must start empty.' }

    $profileName = "WA_A3UE_L_$sessionId"
    $candidateManifestSha256 = (Get-FileHash -LiteralPath $candidateReport -Algorithm SHA256).Hash.ToLowerInvariant()
    $manifestPath = Join-Path $sessionRootPath 'session.json'
    $clientArgs = @('-noLauncher', '-noSplash', '-skipIntro', "-profiles=$profileRoot", "-name=$profileName", "-mod=$cba;$isolatedInidbi;$au;$candidate", '-window')
    $manifest = New-A3UELocalHostManifest $sessionId $clientExe $profileRoot $candidate $candidateReport $candidateHashes $candidateManifestSha256 $iniFolder $clientArgs
    Save-JsonAtomic $manifest $manifestPath
    if (-not $Launch) {
        Write-Output "PREPARED_ONLY sessionId=$sessionId manifest=$manifestPath"
        Write-Output 'Start Arma normally and host the Antistasi mission locally; local host is admin by default and needs no #login.'
        return
    }

    $steam = Get-CimInstance Win32_Process | Where-Object { $_.Name -ieq 'steam.exe' -and $_.ExecutablePath } | Select-Object -First 1
    if (-not $steam) { throw 'Steam must be running before launching local-host Arma.' }
    $runningArma = @(Get-CimInstance Win32_Process | Where-Object { $_.Name -iin @('arma3_x64.exe', 'arma3.exe', 'arma3server_x64.exe', 'arma3launcher.exe') })
    if ($runningArma.Count -gt 0) { throw 'An Arma process is already running; close it before starting a new local-host test session.' }
    $steamArgs = @('-applaunch', '107410') + $clientArgs
    $steamLine = ($steamArgs | ForEach-Object { Quote-Arg $_ }) -join ' '
    $startedAt = [DateTime]::UtcNow
    Start-Process -FilePath ([string]$steam.ExecutablePath) -ArgumentList $steamLine -WorkingDirectory $armaRoot | Out-Null

    $deadline = [DateTime]::UtcNow.AddMinutes($MissionStartupTimeoutMinutes)
    $profileMarker = "-name=$profileName"
    while ([DateTime]::UtcNow -lt $deadline) {
        $processRecord = Get-CimInstance Win32_Process | Where-Object {
            $_.Name -ieq 'arma3_x64.exe' -and $_.ExecutablePath -and
            [IO.Path]::GetFullPath([string]$_.ExecutablePath) -eq $clientExe -and
            [string]$_.CommandLine -like "*$profileMarker*" -and [string]$_.CommandLine -like "*-profiles=$profileRoot*"
        } | Select-Object -First 1
        if ($processRecord) {
            $client = Get-Process -Id ([int]$processRecord.ProcessId) -ErrorAction SilentlyContinue
            if (-not $client) { throw 'Arma client exited before the Antistasi mission reached PostInit.' }
            $manifest.clientPid = [int]$processRecord.ProcessId
            $manifest.clientExe = $clientExe
            $manifest.startedAtUtc = $startedAt.ToString('o')
            Save-JsonAtomic $manifest $manifestPath

            $rptFiles = @(Get-ChildItem -LiteralPath $profileRoot -File -Filter 'Arma3_x64_*.rpt' -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTimeUtc -ge $startedAt.AddSeconds(-3) } | Sort-Object LastWriteTimeUtc -Descending)
            foreach ($rpt in $rptFiles) {
                $identity = Get-ClientIdentity ([int]$processRecord.ProcessId) $clientExe $profileRoot $profileMarker
                if (-not $identity) { throw 'Live Arma PID no longer matches the recorded profile/session markers.' }
                $mission = Get-A3UEMissionEvidence (Get-Content -LiteralPath $rpt.FullName -Raw -Encoding UTF8)
                if ($mission) {
                    $manifest.worldName = $mission.worldName
                    $manifest.missionClass = $mission.missionClass
                    $manifest.missionFile = $mission.missionFile
                    $manifest.status = 'running'
                    $manifest.rptPath = $rpt.FullName
                    $manifest.rptSha256 = (Get-FileHash -LiteralPath $rpt.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
                    Save-JsonAtomic $manifest $manifestPath
                    Write-Output "RUNNING sessionId=$sessionId mission=$($mission.missionClass) manifest=$manifestPath"
                    Write-Output 'Local host is the session admin; no #login or admin credentials were used.'
                    if ($WaitForExit) {
                        while ($true) {
                            $identity = Get-ClientIdentity ([int]$processRecord.ProcessId) $clientExe $profileRoot $profileMarker
                            if (-not $identity) { break }
                            Start-Sleep -Seconds 3
                        }
                        $manifest.status = 'completed'
                        $manifest.completedAtUtc = [DateTime]::UtcNow.ToString('o')
                        if (Test-Path -LiteralPath $rpt.FullName) { $manifest.rptSha256 = (Get-FileHash -LiteralPath $rpt.FullName -Algorithm SHA256).Hash.ToLowerInvariant() }
                        Save-JsonAtomic $manifest $manifestPath
                    }
                    return
                }
            }
        }
        Start-Sleep -Seconds 2
    }
    Write-Output "PREPARED_TIMEOUT sessionId=$sessionId manifest=$manifestPath"
    throw 'Timed out waiting for a fresh Antistasi mission RPT and CBA PostInit. Arma was left open and the session manifest remains prepared.'
}
catch {
    if ($manifest -and $manifestPath -and (Test-Path -LiteralPath $manifestPath)) {
        $manifest.lastError = $_.Exception.Message
        Save-JsonAtomic $manifest $manifestPath
    }
    throw
}
