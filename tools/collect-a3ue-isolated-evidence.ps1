[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$SessionDirectory
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Fail([string]$Message) { throw $Message }

function Test-ContainedPath([string]$Root, [string]$Candidate) {
    $rootPath = [System.IO.Path]::GetFullPath($Root).TrimEnd('\')
    $candidatePath = [System.IO.Path]::GetFullPath($Candidate)
    return $candidatePath.StartsWith($rootPath + '\', [StringComparison]::OrdinalIgnoreCase)
}

function Get-RptFilesWithoutReparsePoints([string]$Root) {
    $files = [System.Collections.Generic.List[System.IO.FileInfo]]::new()
    $pending = [System.Collections.Generic.Stack[string]]::new()
    $pending.Push($Root)
    while ($pending.Count -gt 0) {
        $directory = $pending.Pop()
        foreach ($item in Get-ChildItem -LiteralPath $directory -Force) {
            if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { Fail "Reparse point inside isolated profile tree is not allowed: $($item.FullName)" }
            if ($item.PSIsContainer) { $pending.Push($item.FullName); continue }
            if ([string]::Equals($item.Extension, '.rpt', [StringComparison]::OrdinalIgnoreCase)) { $files.Add($item) }
        }
    }
    return $files
}

function Get-RptEvidence([System.IO.FileInfo]$File, [datetime]$SessionStartedAt, [string]$ProfileRoot) {
    $fullPath = [System.IO.Path]::GetFullPath($File.FullName)
    if (-not (Test-ContainedPath $ProfileRoot $fullPath)) { Fail "RPT path is outside the session profile root: $fullPath" }
    $before = Get-Item -LiteralPath $fullPath -Force
    if (($before.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { Fail "RPT cannot be a reparse point: $fullPath" }
    if ($before.LastWriteTimeUtc -le $SessionStartedAt) { return $null }

    $sha = (Get-FileHash -LiteralPath $fullPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $registration = 0
    $registrationFailure = 0
    $observation = 0
    $scriptErrors = 0
    $errorPattern = '(?i)Error in expression|Error Undefined variable|Undefined variable.*(?:expression|script)|Error .* in .*\.sqf|Script .*error|cannot load script|script .*not found'
    $reader = [System.IO.StreamReader]::new($fullPath, $true)
    try {
        while ($null -ne ($line = $reader.ReadLine())) {
            if ($line.Contains('[WA_A3UE][AIR][AIVEHINIT]')) {
                if ($line.Contains('observer_registered')) { $registration++ }
                if ($line.Contains('observer_registration_failed')) { $registrationFailure++ }
                if ($line.Contains(' observed ')) { $observation++ }
            }
            if ($line -match $errorPattern) { $scriptErrors++ }
        }
    }
    finally { $reader.Dispose() }
    $after = Get-Item -LiteralPath $fullPath -Force
    if ($before.Length -ne $after.Length -or $before.LastWriteTimeUtc -ne $after.LastWriteTimeUtc) { Fail "RPT changed during evidence collection: $fullPath" }

    return [ordered]@{
        relativeFilename = [System.IO.Path]::GetRelativePath($ProfileRoot, $fullPath).Replace('\', '/')
        sizeBytes = $after.Length
        sha256 = $sha
        createdAtUtc = $after.CreationTimeUtc.ToString('o')
        modifiedAtUtc = $after.LastWriteTimeUtc.ToString('o')
        markers = [ordered]@{
            aiVehicleInitRegistrations = $registration
            aiVehicleInitRegistrationFailures = $registrationFailure
            aiVehicleInitObservations = $observation
            sqfScriptErrorMatches = $scriptErrors
        }
    }
}

try {
    if ([string]::IsNullOrWhiteSpace($SessionDirectory) -or $SessionDirectory -match '[";\r\n]') { Fail 'SessionDirectory is empty or contains an unsafe path character.' }
    $session = [System.IO.Path]::GetFullPath($SessionDirectory).TrimEnd('\')
    if (-not (Test-Path -LiteralPath $session -PathType Container)) { Fail 'Session directory does not exist.' }
    $sessionItem = Get-Item -LiteralPath $session -Force
    if (($sessionItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { Fail 'Session directory cannot be a reparse point.' }
    $sessionJson = Join-Path $session 'session.json'
    if (-not (Test-Path -LiteralPath $sessionJson -PathType Leaf)) { Fail 'Expected launcher-created session.json is missing.' }
    $sessionJsonItem = Get-Item -LiteralPath $sessionJson -Force
    if (($sessionJsonItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { Fail 'session.json cannot be a reparse point.' }
    $evidencePath = Join-Path $session 'evidence.json'
    if (Test-Path -LiteralPath $evidencePath) { Fail 'Refusing to overwrite existing evidence.json.' }

    $record = Get-Content -LiteralPath $sessionJson -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($record.format -ne 'war-architect-a3ue-isolated-client-session-v1' -or $record.mode -ne 'client-single-player-only') { Fail 'session.json is not an isolated single-player session created by the A3UE launcher.' }
    if (-not [string]::Equals([System.IO.Path]::GetFullPath([string]$record.sessionDirectory).TrimEnd('\'), $session, [StringComparison]::OrdinalIgnoreCase)) { Fail 'session.json does not belong to the selected session directory.' }
    if ([string]$record.sessionId -notmatch '^[a-f0-9]{32}$') { Fail 'session.json has an invalid unique sessionId.' }
    if ($record.launchRequested -ne $true -or $null -eq $record.spawnedPid -or [int64]$record.spawnedPid -lt 1) { Fail 'Evidence collection requires a launched session with a recorded spawnedPid.' }
    $pidValue = [int]$record.spawnedPid
    $running = Get-Process -Id $pidValue -ErrorAction SilentlyContinue
    if ($running) { Fail "The recorded Arma PID $pidValue is still running; finish the session before collecting evidence." }

    $sessionStartedAt = [datetime]::Parse($record.createdAt, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal)
    $profileRoot = [System.IO.Path]::GetFullPath([string]$record.profileRoot).TrimEnd('\')
    if (-not (Test-Path -LiteralPath $profileRoot -PathType Container)) { Fail 'The unique session profile root is missing.' }
    $profileItem = Get-Item -LiteralPath $profileRoot -Force
    if (($profileItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { Fail 'The session profile root cannot be a reparse point.' }
    if ($record.profileName -ne "WA_A3UE_$($record.sessionId)") { Fail 'session.json profileName is not bound to its unique sessionId.' }

    $logEvidence = [System.Collections.Generic.List[object]]::new()
    foreach ($rpt in Get-RptFilesWithoutReparsePoints $profileRoot) {
        $itemEvidence = Get-RptEvidence $rpt $sessionStartedAt $profileRoot
        if ($null -ne $itemEvidence) { $logEvidence.Add($itemEvidence) }
    }
    if ($logEvidence.Count -eq 0) { Fail 'No RPT newer than session.createdAt was found inside this session profile root.' }

    $totals = [ordered]@{
        rptCount = $logEvidence.Count
        aiVehicleInitRegistrations = 0
        aiVehicleInitRegistrationFailures = 0
        aiVehicleInitObservations = 0
        sqfScriptErrorMatches = 0
    }
    foreach ($log in $logEvidence) {
        $totals.aiVehicleInitRegistrations += $log.markers.aiVehicleInitRegistrations
        $totals.aiVehicleInitRegistrationFailures += $log.markers.aiVehicleInitRegistrationFailures
        $totals.aiVehicleInitObservations += $log.markers.aiVehicleInitObservations
        $totals.sqfScriptErrorMatches += $log.markers.sqfScriptErrorMatches
    }
    $evidence = [ordered]@{
        format = 'war-architect-a3ue-isolated-evidence-v1'
        collectedAtUtc = [datetime]::UtcNow.ToString('o')
        sessionId = $record.sessionId
        sessionJsonSha256 = (Get-FileHash -LiteralPath $sessionJson -Algorithm SHA256).Hash.ToLowerInvariant()
        spawnedPid = $pidValue
        profileRoot = $profileRoot
        sessionStartedAtUtc = $sessionStartedAt.ToString('o')
        logs = @($logEvidence)
        totals = $totals
        contentIncluded = $false
    }
    $json = $evidence | ConvertTo-Json -Depth 8
    $stream = [System.IO.File]::Open($evidencePath, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
    try {
        $writer = [System.IO.StreamWriter]::new($stream, [System.Text.UTF8Encoding]::new($false))
        try { $writer.WriteLine($json); $writer.Flush() } finally { $writer.Dispose() }
    }
    finally { if ($stream) { $stream.Dispose() } }
    Write-Output "Evidence recorded from $($logEvidence.Count) isolated RPT file(s): $evidencePath"
}
catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
}
