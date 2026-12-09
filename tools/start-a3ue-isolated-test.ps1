[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$ArmaExe,
    [Parameter(Mandatory = $true)][string]$WorkshopModDirectory,
    [Parameter(Mandatory = $true)][string]$CandidateModDirectory,
    [object]$DependencyModDirectories = @(),
    [Parameter(Mandatory = $true)][string]$ProfileRoot,
    [Parameter(Mandatory = $true)][string]$SessionDirectory,
    [string]$CandidateManifest,
    [switch]$Launch
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$requiredPbos = @('wa_a3ue_ai.pbo', 'wa_a3ue_air.pbo', 'wa_a3ue_fires.pbo', 'wa_a3ue_integration.pbo')

function Get-FullPath([string]$Value, [string]$Label) {
    if ([string]::IsNullOrWhiteSpace($Value) -or $Value -match '[";\r\n]') { throw "$Label is empty or contains an unsafe command-line character." }
    return [System.IO.Path]::GetFullPath($Value).TrimEnd([char[]]@([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar))
}

function Test-PathOverlap([string]$Left, [string]$Right) {
    $l = $Left.TrimEnd('\')
    $r = $Right.TrimEnd('\')
    return $l.Equals($r, [StringComparison]::OrdinalIgnoreCase) -or
        $l.StartsWith($r + '\', [StringComparison]::OrdinalIgnoreCase) -or
        $r.StartsWith($l + '\', [StringComparison]::OrdinalIgnoreCase)
}

function Assert-NoReparseAncestors([string]$Target, [string]$Label) {
    $cursor = Split-Path -Parent $Target
    while ($cursor) {
        if (Test-Path -LiteralPath $cursor) {
            $item = Get-Item -LiteralPath $cursor -Force
            if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw "$Label has a reparse-point ancestor; refusing an ambiguous output location." }
        }
        $parent = Split-Path -Parent $cursor
        if (-not $parent -or $parent -eq $cursor) { break }
        $cursor = $parent
    }
}

function ConvertTo-WindowsArgument([string]$Value) {
    if ($null -eq $Value) { throw 'Command-line argument cannot be null.' }
    if ($Value.Length -gt 0 -and $Value -notmatch '[\s"]') { return $Value }
    $builder = [System.Text.StringBuilder]::new()
    [void]$builder.Append('"')
    $slashes = 0
    foreach ($character in $Value.ToCharArray()) {
        if ($character -eq '\') { $slashes++; continue }
        if ($character -eq '"') {
            [void]$builder.Append(('\' * (2 * $slashes + 1)))
            [void]$builder.Append('"')
            $slashes = 0
            continue
        }
        if ($slashes -gt 0) { [void]$builder.Append(('\' * $slashes)); $slashes = 0 }
        [void]$builder.Append($character)
    }
    if ($slashes -gt 0) { [void]$builder.Append(('\' * (2 * $slashes))) }
    [void]$builder.Append('"')
    return $builder.ToString()
}

function Get-CandidateHashes([string]$Directory, [string]$ManifestPath) {
    $addonDir = Join-Path $Directory 'addons'
    if (-not (Test-Path -LiteralPath (Join-Path $Directory 'mod.cpp') -PathType Leaf)) { throw 'Candidate mod directory must contain mod.cpp.' }
    if (-not (Test-Path -LiteralPath $addonDir -PathType Container)) { throw 'Candidate mod directory must contain an addons directory.' }
    $actualPboNames = @(Get-ChildItem -LiteralPath $addonDir -File -Filter '*.pbo' | ForEach-Object Name | Sort-Object)
    $requiredNames = @($requiredPbos | Sort-Object)
    if (Compare-Object -ReferenceObject $requiredNames -DifferenceObject $actualPboNames) { throw 'Candidate addons directory must contain exactly the four expected PBOs.' }
    $expected = $null
    if ($ManifestPath) {
        if (-not (Test-Path -LiteralPath $ManifestPath -PathType Leaf)) { throw 'Candidate manifest does not exist.' }
        $manifest = Get-Content -LiteralPath $ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($manifest.PSObject.Properties['candidateBuild'] -and $manifest.candidateBuild.files) { $expected = $manifest.candidateBuild.files }
        elseif ($manifest.PSObject.Properties['files'] -and $manifest.files) { $expected = $manifest.files }
        else { throw 'Candidate manifest must contain files or candidateBuild.files with SHA-256 records.' }
    }
    $hashes = [ordered]@{}
    foreach ($name in $requiredPbos) {
        $file = Join-Path $addonDir $name
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "Required candidate PBO is missing: $name" }
        $actual = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($expected) {
            $record = $expected.$name
            $wanted = if ($record -is [string]) { $record } else { $record.sha256 }
            if ($wanted -notmatch '^[a-fA-F0-9]{64}$') { throw "Manifest is missing a valid SHA-256 for $name." }
            if ($actual -ne $wanted.ToLowerInvariant()) { throw "Candidate PBO hash mismatch: $name" }
        }
        $hashes[$name] = $actual
    }
    if ($expected) {
        $manifestNames = @($expected.PSObject.Properties.Name | Sort-Object)
        $requiredNames = @($requiredPbos | Sort-Object)
        if (Compare-Object -ReferenceObject $requiredNames -DifferenceObject $manifestNames) { throw 'Candidate manifest must pin exactly the four expected PBOs.' }
    }
    return $hashes
}

try {
    $exe = Get-FullPath $ArmaExe 'Arma executable'
    $au = Get-FullPath $WorkshopModDirectory 'Antistasi Ultimate Workshop directory'
    $candidate = Get-FullPath $CandidateModDirectory 'Candidate mod directory'
    $dependencyInput = @($DependencyModDirectories)
    if ($dependencyInput.Count -eq 1 -and $dependencyInput[0] -is [string]) {
        $rawDependencies = $dependencyInput[0]
        if ($rawDependencies.TrimStart().StartsWith('[')) { $dependencyInput = @(ConvertFrom-Json -InputObject $rawDependencies) }
    }
    $dependencies = @($dependencyInput | ForEach-Object { Get-FullPath ([string]$_) 'Dependency mod directory' })
    $profiles = Get-FullPath $ProfileRoot 'Profile root'
    $session = Get-FullPath $SessionDirectory 'Session directory'
    $manifestPath = if ($CandidateManifest) { Get-FullPath $CandidateManifest 'Candidate manifest' } else { $null }

    if ([System.IO.Path]::GetFileName($exe) -ne 'arma3_x64.exe' -or -not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'ArmaExe must be an existing arma3_x64.exe client executable.' }
    if ((Split-Path -Leaf $au) -ne '3020755032' -or (Split-Path -Leaf (Split-Path -Parent $au)) -ne '107410') { throw 'WorkshopModDirectory must be the Antistasi Ultimate Workshop item directory 3020755032 under content\107410.' }
    $meta = Join-Path $au 'meta.cpp'
    if (-not (Test-Path -LiteralPath $meta -PathType Leaf) -or (Get-Content -LiteralPath $meta -Raw -Encoding UTF8) -notmatch '(?m)^\s*publishedid\s*=\s*3020755032\s*;') { throw 'Workshop mod metadata does not verify publishedid 3020755032.' }
    if (-not (Test-Path -LiteralPath $candidate -PathType Container)) { throw 'Candidate mod directory does not exist.' }
    $allModPaths = @($dependencies) + @($au, $candidate)
    $uniqueModPaths = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($modPath in $allModPaths) {
        if (-not (Test-Path -LiteralPath $modPath -PathType Container)) { throw "Mod directory does not exist: $modPath" }
        if (-not $uniqueModPaths.Add($modPath)) { throw "Duplicate mod directory in ordered mod list: $modPath" }
    }
    foreach ($dependency in $dependencies) {
        if (Test-PathOverlap $dependency $candidate) { throw 'Dependency mod directories cannot overlap the candidate mod directory.' }
    }
    $workshopRoot = [System.IO.Path]::GetFullPath((Join-Path (Split-Path -Parent $au) '..')).TrimEnd('\')
    if (Test-PathOverlap $candidate $workshopRoot) { throw 'Candidate mod directory cannot be inside or contain the Steam Workshop tree.' }
    $armaRoot = Split-Path -Parent $exe
    foreach ($output in @($profiles, $session)) {
        if (Test-PathOverlap $output $workshopRoot) { throw 'Profile and session outputs must be outside and disjoint from Steam Workshop.' }
        if (Test-PathOverlap $output $candidate) { throw 'Profile and session outputs must be separate from the candidate mod directory.' }
        if (Test-PathOverlap $output $armaRoot) { throw 'Profile and session outputs must be separate from the Arma installation.' }
        if (Test-Path -LiteralPath $output) { throw "Refusing to reuse existing output/profile path: $output" }
        Assert-NoReparseAncestors $output 'Output path'
    }
    if (Test-PathOverlap $profiles $session) { throw 'Profile root and session directory must be separate, non-overlapping paths.' }

    $hashes = Get-CandidateHashes $candidate $manifestPath
    if ($Launch -and -not $manifestPath) { throw 'Actual launch requires a supplied candidate manifest with all four expected SHA-256 hashes; without it only a dry-run plan is allowed.' }
    if ($Launch -and (Get-Process -Name 'arma3_x64' -ErrorAction SilentlyContinue)) { throw 'An Arma client is already running; close or finish that session before the isolated launch.' }

    $sessionId = [guid]::NewGuid().ToString('N')
    $profileName = "WA_A3UE_$sessionId"
    $configDirectory = Join-Path $session 'config'
    $engineConfig = Join-Path $configDirectory 'basic.cfg'
    $modLine = (@($dependencies) + @($au, $candidate)) -join ';'
    $argv = @('-noLauncher', '-noSplash', '-skipIntro', '-world=empty', "-profiles=$profiles", "-name=$profileName", "-cfg=$engineConfig", "-mod=$modLine")
    $quotedCommandLine = ($argv | ForEach-Object { ConvertTo-WindowsArgument $_ }) -join ' '
    $identity = [ordered]@{
        format = 'war-architect-a3ue-isolated-client-session-v1'
        sessionId = $sessionId
        mode = 'client-single-player-only'
        launchRequested = [bool]$Launch
        createdAt = [DateTime]::UtcNow.ToString('o')
        armaExe = $exe
        workshopModDirectory = $au
        workshopPublishedId = '3020755032'
        dependencyModDirectories = $dependencies
        candidateModDirectory = $candidate
        candidatePboSha256 = $hashes
        candidateManifest = $manifestPath
        candidateManifestSha256 = if ($manifestPath) { (Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256).Hash.ToLowerInvariant() } else { $null }
        profileRoot = $profiles
        profileName = $profileName
        configPath = $engineConfig
        sessionDirectory = $session
        argv = $argv
        windowsCommandLine = $quotedCommandLine
        spawnedPid = $null
        processRecordedAt = $null
    }

    New-Item -ItemType Directory -Path $session -Force:$false | Out-Null
    $identityPath = Join-Path $session 'session.json'
    $identity | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $identityPath -Encoding UTF8
    Write-Output ("Candidate PBO SHA-256: " + ($hashes | ConvertTo-Json -Compress))
    if (-not $Launch) {
        Write-Output "DRY RUN. No Arma process was started. Session plan: $identityPath"
        exit 0
    }

    New-Item -ItemType Directory -Path $profiles -Force:$false | Out-Null
    New-Item -ItemType Directory -Path $configDirectory -Force:$false | Out-Null
    Set-Content -LiteralPath $engineConfig -Value 'language="English";' -Encoding ASCII
    $process = Start-Process -FilePath $exe -ArgumentList $quotedCommandLine -WorkingDirectory (Split-Path -Parent $exe) -PassThru
    $identity.spawnedPid = $process.Id
    $identity.processRecordedAt = [DateTime]::UtcNow.ToString('o')
    $identity | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $identityPath -Encoding UTF8
    Write-Output "Started client-only Arma process PID $($process.Id). No server or headless client was started. Session record: $identityPath"
}
catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
}
