[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$ArmaClientExe,
    [Parameter(Mandatory = $true)][string]$ArmaServerExe,
    [Parameter(Mandatory = $true)][string]$WorkshopModDirectory,
    [Parameter(Mandatory = $true)][string]$CandidateModDirectory,
    [object]$DependencyModDirectories = @(),
    [Parameter(Mandatory = $true)][string]$ProfileRoot,
    [Parameter(Mandatory = $true)][string]$SessionDirectory,
    [Parameter(Mandatory = $true)][string]$CandidateManifest,
    [string]$MissionTemplate = 'Antistasi_Altis.Altis',
    [ValidateRange(2302, 64996)][int]$Port = 23402,
    [ValidateRange(30, 300)][int]$ServerStartupTimeoutSeconds = 180,
    [ValidateRange(30, 300)][int]$ClientNetworkValidationWindowSeconds = 120,
    [switch]$Windowed,
    [switch]$AllowPlayerClientEphemeralUdp,
    [string]$AdminUid = '',
    [switch]$Launch
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$requiredPbos = @('wa_a3ue_ai.pbo', 'wa_a3ue_air.pbo', 'wa_a3ue_fires.pbo', 'wa_a3ue_integration.pbo')
$started = [System.Collections.Generic.List[int]]::new()
$sessionId = ''
$clientExe = ''
$server = $null
$hc = $null
$client = $null
$identity = $null
. (Join-Path $PSScriptRoot 'a3ue-isolated-network-validation.ps1')

function FullPath([string]$Value, [string]$Label) {
    if ([string]::IsNullOrWhiteSpace($Value) -or $Value -match '[";\r\n]') { throw "$Label is empty or contains an unsafe command-line character." }
    return [System.IO.Path]::GetFullPath($Value).TrimEnd([char[]]@([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar))
}

function Overlap([string]$Left, [string]$Right) {
    $l = $Left.TrimEnd('\'); $r = $Right.TrimEnd('\')
    return $l.Equals($r, [StringComparison]::OrdinalIgnoreCase) -or
        $l.StartsWith($r + '\', [StringComparison]::OrdinalIgnoreCase) -or
        $r.StartsWith($l + '\', [StringComparison]::OrdinalIgnoreCase)
}

function QuoteArg([string]$Value) {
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

function AssertNoReparseAncestors([string]$Target) {
    $cursor = Split-Path -Parent $Target
    while ($cursor) {
        if (Test-Path -LiteralPath $cursor) {
            $item = Get-Item -LiteralPath $cursor -Force
            if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw "Output path has a reparse-point ancestor: $cursor" }
        }
        $parent = Split-Path -Parent $cursor
        if (-not $parent -or $parent -eq $cursor) { break }
        $cursor = $parent
    }
}

try {
    $clientExe = FullPath $ArmaClientExe 'Arma client executable'
    $serverExe = FullPath $ArmaServerExe 'Arma server executable'
    $steamProcess = Get-CimInstance Win32_Process | Where-Object { $_.Name -eq 'steam.exe' -and $_.ExecutablePath } | Select-Object -First 1
    if ($Launch -and -not $steamProcess) { throw 'Steam must be running so the player client can initialize SteamAPI and authenticate to the local server.' }
    $steamExe = if ($steamProcess) { FullPath ([string]$steamProcess.ExecutablePath) 'Steam executable' } else { $null }
    $au = FullPath $WorkshopModDirectory 'Antistasi Ultimate Workshop directory'
    $candidate = FullPath $CandidateModDirectory 'Extender candidate directory'
    $profiles = FullPath $ProfileRoot 'Isolated profile root'
    $session = FullPath $SessionDirectory 'Isolated session directory'
    $manifestPath = FullPath $CandidateManifest 'Candidate manifest'
    if (-not [string]::IsNullOrWhiteSpace($AdminUid) -and $AdminUid -cnotmatch '\A[0-9]{17}\z') { throw 'AdminUid must be a 17-digit Steam UID.' }
    if ([IO.Path]::GetFileName($clientExe) -ne 'arma3_x64.exe' -or -not (Test-Path -LiteralPath $clientExe -PathType Leaf)) { throw 'ArmaClientExe must be an existing arma3_x64.exe.' }
    if ([IO.Path]::GetFileName($serverExe) -ne 'arma3server_x64.exe' -or -not (Test-Path -LiteralPath $serverExe -PathType Leaf)) { throw 'ArmaServerExe must be an existing arma3server_x64.exe.' }
    if ((Split-Path -Parent $clientExe) -ne (Split-Path -Parent $serverExe)) { throw 'Client and dedicated server must be from the same Arma installation.' }
    if ((Split-Path -Leaf $au) -ne '3020755032' -or (Split-Path -Leaf (Split-Path -Parent $au)) -ne '107410') { throw 'WorkshopModDirectory must be AU item 3020755032 under content\107410.' }
    if ((Get-Content -LiteralPath (Join-Path $au 'meta.cpp') -Raw -Encoding UTF8) -notmatch '(?m)^\s*publishedid\s*=\s*3020755032\s*;') { throw 'AU Workshop metadata did not verify publishedid 3020755032.' }
    if ($MissionTemplate -cnotmatch '\A[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\z') { throw 'MissionTemplate must be a simple missionName.terrainName value.' }
    if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { throw 'CandidateManifest does not exist.' }
    $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($manifest.verified -ne $true -or -not $manifest.candidateBuild.files) { throw 'CandidateManifest must be a verified report with candidateBuild.files.' }

    $dependencies = @($DependencyModDirectories)
    if ($dependencies.Count -eq 1 -and $dependencies[0] -is [string] -and ([string]$dependencies[0]).TrimStart().StartsWith('[')) {
        $dependencies = @(ConvertFrom-Json -InputObject ([string]$dependencies[0]))
    }
    $dependencies = @($dependencies | ForEach-Object { FullPath ([string]$_) 'Dependency mod directory' })
    $modPaths = @($dependencies) + @($au, $candidate)
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($path in $modPaths) {
        if (-not (Test-Path -LiteralPath $path -PathType Container)) { throw "Mod directory not found: $path" }
        if (-not $seen.Add($path)) { throw "Duplicate mod path: $path" }
    }
    foreach ($dependency in $dependencies) { if (Overlap $dependency $candidate) { throw 'Dependency directory overlaps the candidate.' } }
    $steamTree = [IO.Path]::GetFullPath((Join-Path (Split-Path -Parent $au) '..')).TrimEnd('\')
    $armaRoot = Split-Path -Parent $clientExe
    foreach ($output in @($profiles, $session)) {
        if (Overlap $output $steamTree -or Overlap $output $armaRoot -or Overlap $output $candidate) { throw 'Profile and session outputs must be outside and disjoint from Steam Workshop, Arma, and the candidate.' }
        if (Test-Path -LiteralPath $output) { throw "Refusing to reuse output path: $output" }
        AssertNoReparseAncestors $output
    }
    if (Overlap $profiles $session) { throw 'Profile and session roots must be separate.' }
    if ($Launch) {
        $portConflict = Get-A3UEIsolatedPortConflict -Port $Port
        if ($portConflict) { throw "$($portConflict.Protocol) port $($portConflict.Port) is already bound." }
    }
    if ($Launch -and (Get-Process -Name arma3_x64, arma3server_x64 -ErrorAction SilentlyContinue)) { throw 'An Arma client or dedicated server is already running; refusing to interfere.' }

    $hashes = [ordered]@{}
    foreach ($name in $requiredPbos) {
        $file = Join-Path (Join-Path $candidate 'addons') $name
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "Candidate is missing $name" }
        $actual = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
        $record = $manifest.candidateBuild.files.$name
        if (-not $record -or ([string]$record.sha256).ToLowerInvariant() -ne $actual) { throw "Candidate hash does not match verified manifest: $name" }
        $hashes[$name] = $actual
    }
    if (Compare-Object -ReferenceObject (@($requiredPbos | Sort-Object)) -DifferenceObject (@($manifest.candidateBuild.files.PSObject.Properties.Name | Sort-Object))) { throw 'Manifest must pin exactly the four extender PBOs.' }

    $sessionId = [guid]::NewGuid().ToString('N')
    $serverProfileName = "WA_A3UE_S_$sessionId"
    $hcProfileName = "WA_A3UE_HC_$sessionId"
    $clientProfileName = "WA_A3UE_P_$sessionId"
    $serverProfiles = Join-Path $profiles 'server'
    $hcProfiles = Join-Path $profiles 'headless-client'
    $clientProfiles = Join-Path $profiles 'player-client'
    $configDirectory = Join-Path $session 'config'
    $serverCfg = Join-Path $configDirectory 'server.cfg'
    $serverBasic = Join-Path $configDirectory 'server-basic.cfg'
    $adminPassword = 'WA' + ([guid]::NewGuid().ToString('N').Substring(0, 12))
    $adminAllowlist = 'admins[] = {};'
    if (-not [string]::IsNullOrWhiteSpace($AdminUid)) { $adminAllowlist = "admins[] = { `"$AdminUid`" };" }
    $modLine = (@($dependencies) + @($au, $candidate)) -join ';'
    $serverText = @"
hostname = "War Architect isolated A3UE test";
password = "";
passwordAdmin = "$adminPassword";
$adminAllowlist
maxPlayers = 6;
verifySignatures = 0;
BattlEye = 0;
persistent = 1;
loopback = 1;
kickDuplicate = 0;
headlessClients[] = { "127.0.0.1" };
localClient[] = { "127.0.0.1" };
class Missions {
    class A3UE_Isolated_Test {
        template = "$MissionTemplate";
        difficulty = "Regular";
    };
};
"@
    $identity = [ordered]@{
        format = 'war-architect-a3ue-isolated-mp-session-v1'
        sessionId = $sessionId
        mode = 'dedicated-server-headless-client-player'
        launchRequested = [bool]$Launch
        createdAt = [DateTime]::UtcNow.ToString('o')
        armaClientExe = $clientExe
        armaServerExe = $serverExe
        steamExe = $steamExe
        steamAppId = '107410'
        workshopModDirectory = $au
        workshopPublishedId = '3020755032'
        dependencyModDirectories = $dependencies
        candidateModDirectory = $candidate
        candidatePboSha256 = $hashes
        candidateManifest = $manifestPath
        candidateManifestSha256 = (Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256).Hash.ToLowerInvariant()
        missionTemplate = $MissionTemplate
        port = $Port
        serverStartupTimeoutSeconds = $ServerStartupTimeoutSeconds
        clientNetworkValidationWindowSeconds = $ClientNetworkValidationWindowSeconds
        allowPlayerClientEphemeralUdp = [bool]$AllowPlayerClientEphemeralUdp
        playerClientUdpAllowance = if ($AllowPlayerClientEphemeralUdp) { 'player-client PID only; IPv4 wildcard 0.0.0.0; UDP dynamic port range 49152-65535; server and HC remain loopback-only' } else { 'none' }
        profileRoot = $profiles
        serverProfileDirectory = $serverProfiles
        hcProfileDirectory = $hcProfiles
        clientProfileDirectory = $clientProfiles
        sessionDirectory = $session
        serverProfileName = $serverProfileName
        hcProfileName = $hcProfileName
        clientProfileName = $clientProfileName
        serverConfig = $serverCfg
        spawnedProcesses = @()
    }
    New-Item -ItemType Directory -Path $session -Force:$false | Out-Null
    New-Item -ItemType Directory -Path $configDirectory -Force:$false | Out-Null
    Set-Content -LiteralPath $serverCfg -Value $serverText -Encoding ASCII
    Set-Content -LiteralPath $serverBasic -Value 'language="English";' -Encoding ASCII
    $sessionJson = Join-Path $session 'session.json'
    $networkObservationPath = Join-Path $session 'network-observations.jsonl'
    $endpointValidationFailurePath = Join-Path $session 'endpoint-validation-failures.jsonl'
    $clientUdpObservationPath = Join-Path $session 'client-udp-observations.jsonl'
    $reportedExternalConnections = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $reportedEndpointFailures = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $reportedAllowedClientUdp = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $identity | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $sessionJson -Encoding UTF8
    Write-Output ("Candidate SHA-256: " + ($hashes | ConvertTo-Json -Compress))
    if (-not $Launch) { Write-Output "DRY RUN. No Arma process was started. Session plan: $sessionJson"; exit 0 }

    New-Item -ItemType Directory -Path $serverProfiles -Force:$false | Out-Null
    New-Item -ItemType Directory -Path $hcProfiles -Force:$false | Out-Null
    New-Item -ItemType Directory -Path $clientProfiles -Force:$false | Out-Null
    $serverArgs = @('-ip=127.0.0.1', "-config=$serverCfg", "-cfg=$serverBasic", "-profiles=$serverProfiles", "-name=$serverProfileName", "-port=$Port", "-steamPort=$($Port + 1)", "-steamQueryPort=$($Port + 2)", "-mod=$modLine", '-world=empty', '-noSound', '-noPause', '-autoInit')
    $serverLine = ($serverArgs | ForEach-Object { QuoteArg $_ }) -join ' '
    $server = Start-Process -FilePath $serverExe -ArgumentList $serverLine -WorkingDirectory (Split-Path -Parent $serverExe) -WindowStyle Hidden -PassThru
    $started.Add($server.Id)
    $identity.spawnedProcesses += [ordered]@{role='server';pid=$server.Id;exe=$serverExe;argv=$serverArgs;startedAtUtc=[DateTime]::UtcNow.ToString('o')}
    $identity | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $sessionJson -Encoding UTF8
    $serverStartupDeadline = [DateTime]::UtcNow.AddSeconds($ServerStartupTimeoutSeconds)
    $networkStatus = $null
    do {
        if (-not (Get-Process -Id $server.Id -ErrorAction SilentlyContinue)) { throw 'Dedicated server exited during its startup window; keep the session and inspect its RPT.' }
        $serverUdpEndpoints = @(Get-NetUDPEndpoint -ErrorAction Stop)
        $serverTcpSnapshot = Get-A3UETcpEndpointSnapshot
        $networkStatus = Get-A3UEIsolatedServerPortDiagnostics -Port $Port -ProcessId $server.Id -UdpEndpoints $serverUdpEndpoints -TcpListeners $serverTcpSnapshot.Listeners -TcpConnections $serverTcpSnapshot.Connections
        Write-A3UEExternalTcpObservations -NetworkStatus $networkStatus -OutputPath $networkObservationPath -Seen $reportedExternalConnections
        if ($networkStatus.NonLoopbackUdp.Count -gt 0 -or $networkStatus.NonLoopbackTcp.Count -gt 0) {
            Write-A3UEEndpointValidationFailure -NetworkStatus $networkStatus -OutputPath $endpointValidationFailurePath -Seen $reportedEndpointFailures
            $details = $networkStatus | ConvertTo-Json -Compress -Depth 5
            throw "Dedicated server exposed a non-loopback endpoint; refusing to continue the isolated test. Endpoint diagnostics: $details"
        }
        if ($networkStatus.GameUdpFound) { break }
        Start-Sleep -Seconds 2
    } while ([DateTime]::UtcNow -lt $serverStartupDeadline)

    if (-not $networkStatus.Valid) {
        Write-A3UEEndpointValidationFailure -NetworkStatus $networkStatus -OutputPath $endpointValidationFailurePath -Seen $reportedEndpointFailures
        $details = $networkStatus | ConvertTo-Json -Compress -Depth 5
        throw "Dedicated server did not bind its game UDP port within $ServerStartupTimeoutSeconds seconds; refusing to continue the isolated test. Endpoint diagnostics: $details"
    }

    $hcArgs = @('-client', '-ip=127.0.0.1', '-connect=127.0.0.1', "-port=$Port", "-mod=$modLine", "-profiles=$hcProfiles", "-name=$hcProfileName", '-world=empty', '-noSound', '-noPause')
    $hcLine = ($hcArgs | ForEach-Object { QuoteArg $_ }) -join ' '
    $hc = Start-Process -FilePath $serverExe -ArgumentList $hcLine -WorkingDirectory (Split-Path -Parent $serverExe) -WindowStyle Hidden -PassThru
    $started.Add($hc.Id)
    $identity.spawnedProcesses += [ordered]@{role='headless-client';pid=$hc.Id;exe=$serverExe;argv=$hcArgs;startedAtUtc=[DateTime]::UtcNow.ToString('o')}
    $identity | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $sessionJson -Encoding UTF8
    Start-Sleep -Seconds 12
    if (-not (Get-Process -Id $hc.Id -ErrorAction SilentlyContinue)) { throw 'Headless client exited during its connection window; inspect its RPT.' }
    $tcpSnapshot = Get-A3UETcpEndpointSnapshot
    $isolatedNetworkStatus = Get-A3UEIsolatedServerPortDiagnostics -Port $Port -ProcessId $server.Id -AdditionalProcessIds @($hc.Id) -UdpEndpoints @(Get-NetUDPEndpoint -ErrorAction Stop) -TcpListeners $tcpSnapshot.Listeners -TcpConnections $tcpSnapshot.Connections
    Write-A3UEExternalTcpObservations -NetworkStatus $isolatedNetworkStatus -OutputPath $networkObservationPath -Seen $reportedExternalConnections
    Write-A3UEEndpointValidationFailure -NetworkStatus $isolatedNetworkStatus -OutputPath $endpointValidationFailurePath -Seen $reportedEndpointFailures
    if (-not $isolatedNetworkStatus.Valid) {
        $details = $isolatedNetworkStatus | ConvertTo-Json -Compress -Depth 5
        throw "Dedicated server or headless client failed loopback endpoint validation; refusing to continue the isolated test. Endpoint diagnostics: $details"
    }

    $clientArgs = @('-noLauncher', '-noSplash', '-skipIntro', '-ip=127.0.0.1', '-connect=127.0.0.1', "-port=$Port", "-profiles=$clientProfiles", "-name=$clientProfileName", "-mod=$modLine")
    if ($Windowed) { $clientArgs += '-window' }
    $clientLaunchStartedAt = [DateTime]::UtcNow
    $steamLaunchArgs = @('-applaunch', '107410') + $clientArgs
    $steamLaunchLine = ($steamLaunchArgs | ForEach-Object { QuoteArg $_ }) -join ' '
    Start-Process -FilePath $steamExe -ArgumentList $steamLaunchLine -WorkingDirectory (Split-Path -Parent $steamExe) | Out-Null
    $client = $null
    $deadline = [DateTime]::UtcNow.AddMinutes(3)
    while (-not $client -and [DateTime]::UtcNow -lt $deadline) {
        $tcpSnapshot = Get-A3UETcpEndpointSnapshot
        $serverAndHcStatus = Get-A3UEIsolatedServerPortDiagnostics -Port $Port -ProcessId $server.Id -AdditionalProcessIds @($hc.Id) -UdpEndpoints @(Get-NetUDPEndpoint -ErrorAction Stop) -TcpListeners $tcpSnapshot.Listeners -TcpConnections $tcpSnapshot.Connections
        Write-A3UEExternalTcpObservations -NetworkStatus $serverAndHcStatus -OutputPath $networkObservationPath -Seen $reportedExternalConnections
        Write-A3UEEndpointValidationFailure -NetworkStatus $serverAndHcStatus -OutputPath $endpointValidationFailurePath -Seen $reportedEndpointFailures
        if (-not $serverAndHcStatus.Valid) {
            $details = $serverAndHcStatus | ConvertTo-Json -Compress -Depth 5
            throw "Dedicated server or headless client failed loopback endpoint validation while waiting for the player client. Endpoint diagnostics: $details"
        }
        $clientProcess = Get-CimInstance Win32_Process | Where-Object {
            $_.ExecutablePath -eq $clientExe -and $_.CommandLine -like "*WA_A3UE_P_$sessionId*"
        } | Select-Object -First 1
        if ($clientProcess) { $client = Get-Process -Id ([int]$clientProcess.ProcessId) -ErrorAction SilentlyContinue }
        if (-not $client) { Start-Sleep -Seconds 1 }
    }
    if (-not $client) { throw 'Steam did not start the expected player client within three minutes; inspect Steam and Arma logs.' }
    $started.Add($client.Id)
    $identity.spawnedProcesses += [ordered]@{role='player-client';pid=$client.Id;exe=$clientExe;argv=$clientArgs;launchMethod='steam-applaunch';steamAppId='107410';startedAtUtc=$clientLaunchStartedAt.ToString('o')}
    $identity | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $sessionJson -Encoding UTF8
    $clientNetworkValidationDeadline = [DateTime]::UtcNow.AddSeconds($ClientNetworkValidationWindowSeconds)
    do {
        $testProcessIds = @($server.Id, $hc.Id, $client.Id)
        $liveTestProcesses = @($testProcessIds | Where-Object { Get-Process -Id $_ -ErrorAction SilentlyContinue })
        if ($liveTestProcesses.Count -ne 3) { throw 'Dedicated server, headless client, or player client exited during network validation.' }
        $tcpSnapshot = Get-A3UETcpEndpointSnapshot
        $clientUdpAllowance = if ($AllowPlayerClientEphemeralUdp) { [int]$client.Id } else { 0 }
        $isolatedNetworkStatus = Get-A3UEIsolatedServerPortDiagnostics -Port $Port -ProcessId $server.Id -AdditionalProcessIds @($hc.Id, $client.Id) -AllowedPlayerClientUdpProcessId $clientUdpAllowance -UdpEndpoints @(Get-NetUDPEndpoint -ErrorAction Stop) -TcpListeners $tcpSnapshot.Listeners -TcpConnections $tcpSnapshot.Connections
        Write-A3UEExternalTcpObservations -NetworkStatus $isolatedNetworkStatus -OutputPath $networkObservationPath -Seen $reportedExternalConnections
        Write-A3UEAllowedPlayerClientUdpObservations -NetworkStatus $isolatedNetworkStatus -OutputPath $clientUdpObservationPath -Seen $reportedAllowedClientUdp
        Write-A3UEEndpointValidationFailure -NetworkStatus $isolatedNetworkStatus -OutputPath $endpointValidationFailurePath -Seen $reportedEndpointFailures
        if (-not $isolatedNetworkStatus.Valid) {
            $details = $isolatedNetworkStatus | ConvertTo-Json -Compress -Depth 5
            throw "Dedicated server, headless client, or player client exposed a non-loopback endpoint during startup validation; refusing to continue the isolated test. Endpoint diagnostics: $details"
        }
        Start-Sleep -Seconds 2
    } while ([DateTime]::UtcNow -lt $clientNetworkValidationDeadline)
    Write-Output "Started isolated AU mission $MissionTemplate on port $Port with server PID $($server.Id), HC PID $($hc.Id), player PID $($client.Id). Session: $sessionJson"
    Write-Output 'The initial network window passed. Continuing endpoint monitoring until the player client exits; close that client to finish this isolated session.'
    while (Get-Process -Id $client.Id -ErrorAction SilentlyContinue) {
        foreach ($process in @($server, $hc, $client)) {
            $current = Get-Process -Id $process.Id -ErrorAction SilentlyContinue
            if (-not $current -or $current.Path -ne $process.Path) { throw "Recorded Arma process $($process.Id) exited or changed identity during the monitored session." }
        }
        $tcpSnapshot = Get-A3UETcpEndpointSnapshot
        $clientUdpAllowance = if ($AllowPlayerClientEphemeralUdp) { [int]$client.Id } else { 0 }
        $isolatedNetworkStatus = Get-A3UEIsolatedServerPortDiagnostics -Port $Port -ProcessId $server.Id -AdditionalProcessIds @($hc.Id, $client.Id) -AllowedPlayerClientUdpProcessId $clientUdpAllowance -UdpEndpoints @(Get-NetUDPEndpoint -ErrorAction Stop) -TcpListeners $tcpSnapshot.Listeners -TcpConnections $tcpSnapshot.Connections
        Write-A3UEExternalTcpObservations -NetworkStatus $isolatedNetworkStatus -OutputPath $networkObservationPath -Seen $reportedExternalConnections
        Write-A3UEAllowedPlayerClientUdpObservations -NetworkStatus $isolatedNetworkStatus -OutputPath $clientUdpObservationPath -Seen $reportedAllowedClientUdp
        Write-A3UEEndpointValidationFailure -NetworkStatus $isolatedNetworkStatus -OutputPath $endpointValidationFailurePath -Seen $reportedEndpointFailures
        if (-not $isolatedNetworkStatus.Valid) {
            $details = $isolatedNetworkStatus | ConvertTo-Json -Compress -Depth 5
            throw "Dedicated server, headless client, or player client failed loopback endpoint validation during the monitored session. Endpoint diagnostics: $details"
        }
        Start-Sleep -Seconds 2
    }
    foreach ($process in @($server, $hc)) {
        $current = Get-Process -Id $process.Id -ErrorAction SilentlyContinue
        if ($current -and $current.Path -eq $process.Path) { Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue }
    }
    Write-Output 'Player client exited; stopped the remaining recorded server and HC test processes.'
}
catch {
    foreach ($pidValue in $started) {
        $current = Get-Process -Id $pidValue -ErrorAction SilentlyContinue
        $expectedExe = if ($server -and $server.Id -eq $pidValue) { $serverExe } elseif ($hc -and $hc.Id -eq $pidValue) { $serverExe } elseif ($client -and $client.Id -eq $pidValue) { $clientExe } else { $null }
        if ($current -and $expectedExe -and $current.Path -eq $expectedExe) { Stop-Process -Id $pidValue -Force -ErrorAction SilentlyContinue }
    }
    if ($sessionId -and $clientExe) {
        $lateClient = Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object {
            $_.ExecutablePath -eq $clientExe -and $_.CommandLine -like "*WA_A3UE_P_$sessionId*"
        } | Select-Object -First 1
        if ($lateClient) { Stop-Process -Id ([int]$lateClient.ProcessId) -Force -ErrorAction SilentlyContinue }
    }
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
}
