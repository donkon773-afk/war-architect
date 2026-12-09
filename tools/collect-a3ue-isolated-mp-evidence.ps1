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
            if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { Fail "Reparse point inside isolated profile tree is not allowed: $($item.Name)" }
            if ($item.PSIsContainer) { $pending.Push($item.FullName); continue }
            if ([string]::Equals($item.Extension, '.rpt', [StringComparison]::OrdinalIgnoreCase)) { $files.Add($item) }
        }
    }
    return $files
}

function Get-RptEvidence([System.IO.FileInfo]$File, [datetime]$SessionStartedAtUtc, [string]$ProfileRoot) {
    $fullPath = [System.IO.Path]::GetFullPath($File.FullName)
    if (-not (Test-ContainedPath $ProfileRoot $fullPath)) { Fail 'RPT path is outside the isolated profile root.' }
    $before = Get-Item -LiteralPath $fullPath -Force
    if (($before.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { Fail 'RPT cannot be a reparse point.' }
    if ($before.LastWriteTimeUtc -le $SessionStartedAtUtc) { return $null }

    $markers = [ordered]@{
        missionFileLines = 0
        postInitFinished = 0
        aiRuntimeInitialized = 0
        aiCbaProposalSettingRegistered = 0
        aiCbaProposalSettingUnavailable = 0
        aiTransportPollerStarted = 0
        aiTacticalContactBatchesAccepted = 0
        aiTacticalContactBatchFailures = 0
        aiContactProbeMarkers = 0
        aiVehicleInitRegistrations = 0
        aiVehicleInitObservations = 0
        artilleryObserverRegistrations = 0
        artilleryObserverRegistrationFailures = 0
        artilleryShotsObserved = 0
        auErrorLines = 0
        missingAddonDependencyLines = 0
        steamApiInitializationFailures = 0
        clientVerificationFailures = 0
        sqfScriptErrorMatches = 0
    }
    $errorPattern = '(?i)Error in expression|Error Undefined variable|Undefined variable.*(?:expression|script)|Error .* in .*\.sqf|Script .*error|cannot load script|script .*not found'
    $reader = [System.IO.StreamReader]::new($fullPath, $true)
    try {
        while ($null -ne ($line = $reader.ReadLine())) {
            if ($line -match 'Mission file:') { $markers.missionFileLines++ }
            if ($line -match 'PostInit finished') { $markers.postInitFinished++ }
            if ($line -match '\[A3UE AI\] runtime initialized') { $markers.aiRuntimeInitialized++ }
            if ($line -match '\[A3UE AI\] CBA proposal setting registered;') { $markers.aiCbaProposalSettingRegistered++ }
            if ($line -match '\[A3UE AI\] CBA proposal setting unavailable;') { $markers.aiCbaProposalSettingUnavailable++ }
            if ($line -match '\[A3UE AI\] dedicated .* transport poller started') { $markers.aiTransportPollerStarted++ }
            if ($line -match '\[A3UE AI\] tactical contact batch accepted') { $markers.aiTacticalContactBatchesAccepted++ }
            if ($line -match '\[A3UE AI\].*tactical.*(?:failed|refused|rejected|unavailable)') { $markers.aiTacticalContactBatchFailures++ }
            if ($line -match '\[A3UE TEST ONLY\]\[CONTACT\]') { $markers.aiContactProbeMarkers++ }
            if ($line.Contains('[WA_A3UE][AIR][AIVEHINIT] observer_registered')) { $markers.aiVehicleInitRegistrations++ }
            if ($line.Contains('[WA_A3UE][AIR][AIVEHINIT] observed ')) { $markers.aiVehicleInitObservations++ }
            if ($line.Contains('[WA_A3UE][FIRES][ARTILLERY] observer_registered')) { $markers.artilleryObserverRegistrations++ }
            if ($line.Contains('[WA_A3UE][FIRES][ARTILLERY] observer_registration_failed')) { $markers.artilleryObserverRegistrationFailures++ }
            if ($line.Contains('[WA_A3UE][FIRES][ARTILLERY] shot_observed')) { $markers.artilleryShotsObserved++ }
            if ($line -match '\| Antistasi \| Error \|') { $markers.auErrorLines++ }
            if ($line -match 'dependent on downloadable content that has been deleted|Warning Message:.*deleted') { $markers.missingAddonDependencyLines++ }
            if ($line -match 'SteamAPI initialization failed') { $markers.steamApiInitializationFailures++ }
            if ($line -match 'Error verifying client data') { $markers.clientVerificationFailures++ }
            if ($line -match $errorPattern) { $markers.sqfScriptErrorMatches++ }
        }
    }
    finally { $reader.Dispose() }
    $after = Get-Item -LiteralPath $fullPath -Force
    if ($before.Length -ne $after.Length -or $before.LastWriteTimeUtc -ne $after.LastWriteTimeUtc) { Fail "RPT changed during evidence collection: $($File.Name)" }

    return [ordered]@{
        relativeFilename = [System.IO.Path]::GetRelativePath($ProfileRoot, $fullPath).Replace('\', '/')
        sizeBytes = $after.Length
        sha256 = (Get-FileHash -LiteralPath $fullPath -Algorithm SHA256).Hash.ToLowerInvariant()
        modifiedAtUtc = $after.LastWriteTimeUtc.ToString('o')
        markers = $markers
    }
}

try {
    if ([string]::IsNullOrWhiteSpace($SessionDirectory) -or $SessionDirectory -match '[";\r\n]') { Fail 'SessionDirectory is empty or contains an unsafe path character.' }
    $session = [System.IO.Path]::GetFullPath($SessionDirectory).TrimEnd('\')
    if (-not (Test-Path -LiteralPath $session -PathType Container)) { Fail 'Session directory does not exist.' }
    $sessionItem = Get-Item -LiteralPath $session -Force
    if (($sessionItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { Fail 'Session directory cannot be a reparse point.' }
    $sessionJson = Join-Path $session 'session.json'
    if (-not (Test-Path -LiteralPath $sessionJson -PathType Leaf)) { Fail 'Launcher-created session.json is missing.' }
    if (Test-Path -LiteralPath (Join-Path $session 'evidence.json')) { Fail 'Refusing to overwrite existing evidence.json.' }
    $record = Get-Content -LiteralPath $sessionJson -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($record.format -ne 'war-architect-a3ue-isolated-mp-session-v1' -or $record.mode -ne 'dedicated-server-headless-client-player') { Fail 'session.json is not an isolated A3UE dedicated-server + HC + player session.' }
    if (-not [string]::Equals([System.IO.Path]::GetFullPath([string]$record.sessionDirectory).TrimEnd('\'), $session, [StringComparison]::OrdinalIgnoreCase)) { Fail 'session.json does not belong to the selected session directory.' }
    if ([string]$record.sessionId -notmatch '^[a-f0-9]{32}$' -or $record.launchRequested -ne $true) { Fail 'session.json has an invalid or unlaunched session identity.' }
    if ($record.spawnedProcesses.Count -ne 3) { Fail 'Expected exactly server, headless-client, and player process records.' }
    $roles = @($record.spawnedProcesses | ForEach-Object { [string]$_.role } | Sort-Object -Unique)
    if (($roles -join ',') -ne 'headless-client,player-client,server') { Fail 'The three recorded process roles are incomplete or duplicated.' }
    foreach ($processRecord in $record.spawnedProcesses) {
        $pidValue = [int]$processRecord.pid
        if ($pidValue -lt 1) { Fail 'A recorded Arma process PID is invalid.' }
        if (Get-Process -Id $pidValue -ErrorAction SilentlyContinue) { Fail "The recorded Arma PID $pidValue is still running; finish the isolated session before collecting evidence." }
    }

    # ConvertFrom-Json may materialize an ISO-8601 Z timestamp as DateTime.
    # Casting that UTC value to string drops the Z, then reparsing treats it as
    # local time and shifts the evidence window by the machine timezone offset.
    $createdAtValue = $record.createdAt
    if ($createdAtValue -is [datetime]) {
        $startedAt = $createdAtValue.ToUniversalTime()
    } else {
        $startedAt = [datetimeoffset]::Parse([string]$createdAtValue, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind).UtcDateTime
    }
    $profileRoot = [System.IO.Path]::GetFullPath([string]$record.profileRoot).TrimEnd('\')
    if (-not (Test-Path -LiteralPath $profileRoot -PathType Container)) { Fail 'Unique session profile root is missing.' }
    if ((Get-Item -LiteralPath $profileRoot -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { Fail 'Session profile root cannot be a reparse point.' }

    $expectedPbos = @('wa_a3ue_ai.pbo', 'wa_a3ue_air.pbo', 'wa_a3ue_fires.pbo', 'wa_a3ue_integration.pbo')
    $pboHashes = [ordered]@{}
    foreach ($name in $expectedPbos) {
        $hash = [string]$record.candidatePboSha256.$name
        if ($hash -notmatch '^[a-f0-9]{64}$') { Fail "Candidate PBO identity is incomplete: $name" }
        $pboHashes[$name] = $hash
    }

    $logs = [System.Collections.Generic.List[object]]::new()
    foreach ($rpt in Get-RptFilesWithoutReparsePoints $profileRoot) {
        $entry = Get-RptEvidence $rpt $startedAt $profileRoot
        if ($null -ne $entry) { $logs.Add($entry) }
    }
    if ($logs.Count -lt 3) { Fail 'Fresh RPT evidence for server, HC, and player is incomplete.' }
    foreach ($role in @('server', 'headless-client', 'player-client')) {
        if (-not ($logs | Where-Object { $_.relativeFilename.StartsWith($role + '/', [StringComparison]::OrdinalIgnoreCase) })) { Fail "No fresh RPT was found for role $role." }
    }

    $networkObservationEvidence = [ordered]@{ present = $false; observationCount = 0; externalTcpEgressCount = 0; contentIncluded = $false }
    $networkObservationPath = Join-Path $session 'network-observations.jsonl'
    if (Test-Path -LiteralPath $networkObservationPath -PathType Leaf) {
        $networkItem = Get-Item -LiteralPath $networkObservationPath -Force
        if (($networkItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0 -or -not (Test-ContainedPath $session $networkItem.FullName)) { Fail 'Network observation log must be a regular file inside the session directory.' }
        $networkLines = [System.IO.File]::ReadAllLines($networkItem.FullName, [System.Text.Encoding]::UTF8)
        if ($networkLines.Count -gt 256) { Fail 'Network observation log exceeds the 256-entry evidence limit.' }
        $recordedPids = @($record.spawnedProcesses | ForEach-Object { [int]$_.pid })
        foreach ($networkLine in $networkLines) {
            if ([string]::IsNullOrWhiteSpace($networkLine) -or $networkLine.Length -gt 2048) { Fail 'Network observation entry is empty or oversized.' }
            try { $networkRow = $networkLine | ConvertFrom-Json -ErrorAction Stop } catch { Fail 'Network observation entry is not valid JSON.' }
            $expectedFields = @('observedAtUtc', 'owningProcess', 'localAddress', 'localPort', 'remoteAddress', 'remotePort', 'state', 'classification')
            $actualFields = @($networkRow.PSObject.Properties.Name)
            if ((($actualFields | Sort-Object) -join ',') -ne (($expectedFields | Sort-Object) -join ',')) { Fail 'Network observation entry has unknown or missing fields.' }
            $observedAt = [datetimeoffset]::MinValue
            $remoteAddress = $null
            if (-not [datetimeoffset]::TryParse([string]$networkRow.observedAtUtc, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$observedAt) -or
                [int]$networkRow.owningProcess -notin $recordedPids -or
                [string]::IsNullOrWhiteSpace([string]$networkRow.localAddress) -or
                [int]$networkRow.localPort -lt 1 -or [int]$networkRow.localPort -gt 65535 -or
                -not [System.Net.IPAddress]::TryParse([string]$networkRow.remoteAddress, [ref]$remoteAddress) -or
                [System.Net.IPAddress]::IsLoopback($remoteAddress) -or
                [int]$networkRow.remotePort -lt 1 -or [int]$networkRow.remotePort -gt 65535 -or
                [string]$networkRow.state -notin @('Established', 'CloseWait', 'SynSent', 'SynReceived', 'FinWait1', 'FinWait2', 'Closing', 'LastAck', 'TimeWait') -or
                [string]$networkRow.classification -ne 'external-tcp-egress-purpose-unverified') { Fail 'Network observation entry failed endpoint identity, range, state, or classification validation.' }
        }
        $networkAfter = Get-Item -LiteralPath $networkObservationPath -Force
        if ($networkItem.Length -ne $networkAfter.Length -or $networkItem.LastWriteTimeUtc -ne $networkAfter.LastWriteTimeUtc) { Fail 'Network observation log changed during evidence collection.' }
        $networkObservationEvidence = [ordered]@{
            present = $true
            relativeFilename = 'network-observations.jsonl'
            sizeBytes = $networkAfter.Length
            sha256 = (Get-FileHash -LiteralPath $networkObservationPath -Algorithm SHA256).Hash.ToLowerInvariant()
            observationCount = $networkLines.Count
            externalTcpEgressCount = $networkLines.Count
            contentIncluded = $false
        }
    }

    $endpointValidationEvidence = [ordered]@{ present = $false; relativeFilename = $null; sizeBytes = 0; sha256 = $null; failedSnapshotCount = 0; contentIncluded = $false }
    $endpointValidationPath = Join-Path $session 'endpoint-validation-failures.jsonl'
    if (Test-Path -LiteralPath $endpointValidationPath -PathType Leaf) {
        $endpointItem = Get-Item -LiteralPath $endpointValidationPath -Force
        if (($endpointItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0 -or -not (Test-ContainedPath $session $endpointItem.FullName)) { Fail 'Endpoint validation evidence must be a regular file inside the session directory.' }
        $endpointLines = [System.IO.File]::ReadAllLines($endpointItem.FullName, [System.Text.Encoding]::UTF8)
        if ($endpointLines.Count -gt 64) { Fail 'Endpoint validation evidence exceeds the 64-snapshot limit.' }
        $recordedPids = @($record.spawnedProcesses | ForEach-Object { [int]$_.pid })
        $expectedPorts = @([int]$record.port..([int]$record.port + 4))
        foreach ($endpointLine in $endpointLines) {
            if ([string]::IsNullOrWhiteSpace($endpointLine) -or $endpointLine.Length -gt 8192) { Fail 'Endpoint validation evidence row is empty or oversized.' }
            try { $endpointRow = $endpointLine | ConvertFrom-Json -ErrorAction Stop } catch { Fail 'Endpoint validation evidence row is not valid JSON.' }
            $expectedFields = @('observedAtUtc', 'serverProcessId', 'processIds', 'expectedPorts', 'gameUdpFound', 'udpViolations', 'tcpListenerViolations', 'classification')
            $actualFields = @($endpointRow.PSObject.Properties.Name)
            if ((($actualFields | Sort-Object) -join ',') -ne (($expectedFields | Sort-Object) -join ',')) { Fail 'Endpoint validation evidence row has unknown or missing fields.' }
            $observedAt = [datetimeoffset]::MinValue
            $rowPids = @($endpointRow.processIds | ForEach-Object { [int]$_ })
            $uniqueRowPids = @($rowPids | Select-Object -Unique)
            $unrecordedRowPids = @($rowPids | Where-Object { $_ -notin $recordedPids })
            $rowPorts = @($endpointRow.expectedPorts | ForEach-Object { [int]$_ } | Sort-Object)
            if (-not [datetimeoffset]::TryParse([string]$endpointRow.observedAtUtc, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$observedAt) -or
                [int]$endpointRow.serverProcessId -notin $recordedPids -or
                $rowPids.Count -lt 1 -or $rowPids.Count -gt 3 -or $uniqueRowPids.Count -ne $rowPids.Count -or
                $unrecordedRowPids.Count -gt 0 -or
                [int]$endpointRow.serverProcessId -notin $rowPids -or
                ($rowPorts -join ',') -ne (@($expectedPorts | Sort-Object) -join ',') -or
                $endpointRow.gameUdpFound -isnot [bool] -or
                [string]$endpointRow.classification -ne 'loopback-endpoint-validation-failed') { Fail 'Endpoint validation evidence failed session identity, port, time, or classification validation.' }
            foreach ($kind in @('udpViolations', 'tcpListenerViolations')) {
                $violations = @($endpointRow.$kind)
                if ($violations.Count -gt 256) { Fail 'Endpoint validation evidence has too many violation rows.' }
                foreach ($violation in $violations) {
                    $violationFields = @($violation.PSObject.Properties.Name)
                    if ((($violationFields | Sort-Object) -join ',') -ne 'localAddress,localPort,owningProcess') { Fail 'Endpoint violation row has unknown or missing fields.' }
                    $address = $null
                    if ([int]$violation.owningProcess -notin $rowPids -or
                        -not [System.Net.IPAddress]::TryParse([string]$violation.localAddress, [ref]$address) -or
                        [System.Net.IPAddress]::IsLoopback($address) -or
                        [int]$violation.localPort -lt 1 -or [int]$violation.localPort -gt 65535) { Fail 'Endpoint violation row failed PID, address, or port validation.' }
                }
            }
        }
        $endpointAfter = Get-Item -LiteralPath $endpointValidationPath -Force
        if ($endpointItem.Length -ne $endpointAfter.Length -or $endpointItem.LastWriteTimeUtc -ne $endpointAfter.LastWriteTimeUtc) { Fail 'Endpoint validation evidence changed during collection.' }
        $endpointValidationEvidence = [ordered]@{
            present = $true
            relativeFilename = 'endpoint-validation-failures.jsonl'
            sizeBytes = $endpointAfter.Length
            sha256 = (Get-FileHash -LiteralPath $endpointValidationPath -Algorithm SHA256).Hash.ToLowerInvariant()
            failedSnapshotCount = $endpointLines.Count
            contentIncluded = $false
        }
    }

    $clientUdpAllowanceEvidence = [ordered]@{ present = $false; endpointCount = 0; relativeFilename = $null; sizeBytes = 0; sha256 = $null; contentIncluded = $false }
    $clientUdpObservationPath = Join-Path $session 'client-udp-observations.jsonl'
    if (Test-Path -LiteralPath $clientUdpObservationPath -PathType Leaf) {
        if ($record.allowPlayerClientEphemeralUdp -ne $true) { Fail 'Player-client UDP allowance evidence exists without an explicit session allowance.' }
        $playerProcess = @($record.spawnedProcesses | Where-Object { [string]$_.role -eq 'player-client' })
        if ($playerProcess.Count -ne 1) { Fail 'Player-client UDP allowance evidence requires exactly one recorded player process.' }
        $udpItem = Get-Item -LiteralPath $clientUdpObservationPath -Force
        if (($udpItem.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0 -or -not (Test-ContainedPath $session $udpItem.FullName)) { Fail 'Player-client UDP observation log must be a regular file inside the session directory.' }
        $udpLines = [System.IO.File]::ReadAllLines($udpItem.FullName, [System.Text.Encoding]::UTF8)
        if ($udpLines.Count -gt 256) { Fail 'Player-client UDP observation log exceeds the 256-entry evidence limit.' }
        foreach ($udpLine in $udpLines) {
            if ([string]::IsNullOrWhiteSpace($udpLine) -or $udpLine.Length -gt 1024) { Fail 'Player-client UDP observation entry is empty or oversized.' }
            try { $udpRow = $udpLine | ConvertFrom-Json -ErrorAction Stop } catch { Fail 'Player-client UDP observation entry is not valid JSON.' }
            $expectedFields = @('observedAtUtc', 'owningProcess', 'localAddress', 'localPort', 'classification')
            $actualFields = @($udpRow.PSObject.Properties.Name)
            $observedAt = [datetimeoffset]::MinValue
            if ((($actualFields | Sort-Object) -join ',') -ne (($expectedFields | Sort-Object) -join ',') -or
                -not [datetimeoffset]::TryParse([string]$udpRow.observedAtUtc, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind, [ref]$observedAt) -or
                [int]$udpRow.owningProcess -ne [int]$playerProcess[0].pid -or
                [string]$udpRow.localAddress -ne '0.0.0.0' -or
                [int]$udpRow.localPort -lt 49152 -or [int]$udpRow.localPort -gt 65535 -or
                [string]$udpRow.classification -ne 'player-client-ephemeral-udp-wildcard') { Fail 'Player-client UDP allowance evidence failed PID, endpoint, time, or classification validation.' }
        }
        $udpAfter = Get-Item -LiteralPath $clientUdpObservationPath -Force
        if ($udpItem.Length -ne $udpAfter.Length -or $udpItem.LastWriteTimeUtc -ne $udpAfter.LastWriteTimeUtc) { Fail 'Player-client UDP observation log changed during evidence collection.' }
        $clientUdpAllowanceEvidence = [ordered]@{
            present = $true
            endpointCount = $udpLines.Count
            relativeFilename = 'client-udp-observations.jsonl'
            sizeBytes = $udpAfter.Length
            sha256 = (Get-FileHash -LiteralPath $clientUdpObservationPath -Algorithm SHA256).Hash.ToLowerInvariant()
            contentIncluded = $false
        }
    }

    $evidence = [ordered]@{
        format = 'war-architect-a3ue-isolated-mp-evidence-v1'
        collectedAtUtc = [datetime]::UtcNow.ToString('o')
        sessionId = [string]$record.sessionId
        sessionJsonSha256 = (Get-FileHash -LiteralPath $sessionJson -Algorithm SHA256).Hash.ToLowerInvariant()
        sessionStartedAtUtc = $startedAt.ToUniversalTime().ToString('o')
        missionTemplate = [string]$record.missionTemplate
        port = [int]$record.port
        candidatePboSha256 = $pboHashes
        processes = @($record.spawnedProcesses | ForEach-Object { [ordered]@{ role = [string]$_.role; executable = [System.IO.Path]::GetFileName([string]$_.exe); startedAtUtc = [string]$_.startedAtUtc } })
        logs = @($logs)
        networkObservations = $networkObservationEvidence
        endpointValidationFailures = $endpointValidationEvidence
        playerClientUdpAllowance = $clientUdpAllowanceEvidence
        contentIncluded = $false
    }
    $json = $evidence | ConvertTo-Json -Depth 10
    $stream = [System.IO.File]::Open((Join-Path $session 'evidence.json'), [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
    try {
        $writer = [System.IO.StreamWriter]::new($stream, [System.Text.UTF8Encoding]::new($false))
        try { $writer.WriteLine($json); $writer.Flush() } finally { $writer.Dispose() }
    }
    finally { if ($stream) { $stream.Dispose() } }
    Write-Output "Evidence recorded from $($logs.Count) isolated MP RPT file(s): $(Join-Path $session 'evidence.json')"
}
catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
}
