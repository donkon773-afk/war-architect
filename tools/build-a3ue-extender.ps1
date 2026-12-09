[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Check', 'Build')]
    [string]$Mode,

    [Parameter(Mandatory = $true)]
    [string]$HemttExe,

    [string]$OutputDirectory
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$projectRoot = Join-Path $repoRoot 'a3ue-extender'
$hemttConfig = Join-Path $projectRoot '.hemtt'
$addonsRoot = Join-Path $projectRoot 'addons'
$addonNames = @('ai', 'air', 'fires', 'integration')

if (-not (Test-Path -LiteralPath (Join-Path $hemttConfig 'project.toml') -PathType Leaf)) {
    throw "HEMTT project configuration was not found under $hemttConfig"
}
foreach ($addonName in $addonNames) {
    $addonPath = Join-Path $addonsRoot $addonName
    if (-not (Test-Path -LiteralPath (Join-Path $addonPath 'config.cpp') -PathType Leaf)) {
        throw "Required Arma addon is incomplete: $addonPath"
    }
    if (-not (Test-Path -LiteralPath (Join-Path $addonPath '$PBOPREFIX$') -PathType Leaf)) {
        throw "Required Arma addon has no `$PBOPREFIX`$ marker: $addonPath"
    }
}

$resolvedHemtt = (Resolve-Path -LiteralPath $HemttExe).Path
$tempRoot = [System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())
$stageRoot = Join-Path $tempRoot ('wa-a3ue-hemtt-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path (Join-Path $stageRoot 'addons') -Force

try {
    Copy-Item -LiteralPath $hemttConfig -Destination $stageRoot -Recurse
    Copy-Item -LiteralPath (Join-Path $projectRoot 'README.md') -Destination $stageRoot
    Copy-Item -LiteralPath (Join-Path $projectRoot 'mod.cpp') -Destination $stageRoot
    foreach ($addonName in $addonNames) {
        Copy-Item -LiteralPath (Join-Path $addonsRoot $addonName) -Destination (Join-Path $stageRoot 'addons') -Recurse
    }

    Push-Location -LiteralPath $stageRoot
    try {
        & $resolvedHemtt check
        if ($LASTEXITCODE -ne 0) {
            throw "HEMTT check failed with exit code $LASTEXITCODE"
        }

        if ($Mode -eq 'Build') {
            if ([string]::IsNullOrWhiteSpace($OutputDirectory)) {
                throw 'OutputDirectory is required in Build mode.'
            }
            $outputPath = [System.IO.Path]::GetFullPath($OutputDirectory)
            if (Test-Path -LiteralPath $outputPath) {
                throw "Refusing to overwrite an existing candidate directory: $outputPath"
            }

            & $resolvedHemtt build
            if ($LASTEXITCODE -ne 0) {
                throw "HEMTT build failed with exit code $LASTEXITCODE"
            }

            $builtPath = Join-Path $stageRoot '.hemttout/build'
            $pboCount = @(Get-ChildItem -LiteralPath (Join-Path $builtPath 'addons') -Filter '*.pbo' -File).Count
            if ($pboCount -ne $addonNames.Count) {
                throw "Expected $($addonNames.Count) addon PBOs, found $pboCount under $builtPath"
            }

            $outputParent = Split-Path -Parent $outputPath
            $null = New-Item -ItemType Directory -Path $outputParent -Force
            Copy-Item -LiteralPath $builtPath -Destination $outputPath -Recurse
            Write-Output "Candidate built at $outputPath"
        }
    }
    finally {
        Pop-Location
    }
}
finally {
    $resolvedStage = [System.IO.Path]::GetFullPath($stageRoot)
    if (-not $resolvedStage.StartsWith($tempRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to remove stage outside temporary storage: $resolvedStage"
    }
    Remove-Item -LiteralPath $resolvedStage -Recurse -Force
}
