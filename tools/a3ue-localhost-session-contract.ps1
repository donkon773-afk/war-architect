function Get-A3UEMissionEvidence([string]$RptText) {
    # Arma RPT prefixes these identity lines with its elapsed session clock (HH:MM:SS).
    $missionMatch = [regex]::Match($RptText, '(?m)^\s*(?:\d{2}:\d{2}:\d{2}\s+)?Mission file:\s*(Antistasi_[A-Za-z0-9_-]+)\s*$')
    $worldMatch = [regex]::Match($RptText, '(?m)^\s*(?:\d{2}:\d{2}:\d{2}\s+)?Mission world:\s*([A-Za-z0-9_-]+)\s*$')
    if (-not $missionMatch.Success -or -not $worldMatch.Success) { return $null }
    $missionName = $missionMatch.Groups[1].Value
    $worldName = $worldMatch.Groups[1].Value
    $cbaPattern = '(?s)MISSIONINIT:\s*missionName=' + [regex]::Escape($missionName) + ',.*?worldName=' + [regex]::Escape($worldName) + ',.*?PostInit finished\.'
    if (-not [regex]::IsMatch($RptText, $cbaPattern)) { return $null }
    return [pscustomobject]@{ missionName = $missionName; worldName = $worldName; missionClass = $missionName; missionFile = "$missionName.$worldName" }
}

function New-A3UELocalHostManifest([string]$SessionId, [string]$ClientExe, [string]$ProfileRoot, [string]$CandidateDirectory, [string]$CandidateManifestPath, [object]$CandidatePboSha256, [string]$CandidateManifestSha256, [string]$IniFolder, [string[]]$ClientArgs) {
    if ($SessionId -cnotmatch '\A[0-9a-f]{32}\z') { throw 'sessionId must be 32 lowercase hexadecimal characters.' }
    if ($CandidateManifestSha256 -cnotmatch '\A[0-9a-f]{64}\z') { throw 'candidateManifestSha256 must be a lowercase SHA-256 digest.' }
    return [ordered]@{
        format = 'war-architect-a3ue-localhost-session-v1'
        status = 'prepared'
        sessionId = $SessionId
        mode = 'local-host'
        startedAtUtc = $null
        clientPid = $null
        clientArgs = @($ClientArgs)
        clientExe = $ClientExe
        profileRoot = $ProfileRoot
        candidateDirectory = $CandidateDirectory
        candidateManifestPath = $CandidateManifestPath
        candidatePboSha256 = $CandidatePboSha256
        candidateManifestSha256 = $CandidateManifestSha256
        worldName = $null
        missionClass = $null
        missionFile = $null
        transport = [ordered]@{
            iniFolder = $IniFolder
            setupDbName = "WA_A3UE_setup_$SessionId"
        }
    }
}
