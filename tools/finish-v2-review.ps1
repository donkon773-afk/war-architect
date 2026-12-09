$ErrorActionPreference = 'Stop'
$reviewRoot = 'C:\Users\Admin\Architect War\dist\australia2038'
$review = Get-Content -LiteralPath (Join-Path $reviewRoot 'review-latest.json') -Raw | ConvertFrom-Json
$reviewProfile = [IO.Path]::GetFullPath($review.profile)
if (!$reviewProfile.StartsWith((Join-Path $reviewRoot 'qa-sessions\'), [StringComparison]::OrdinalIgnoreCase)) { throw 'Not an isolated review profile' }
$owned = Get-CimInstance Win32_Process -Filter "ProcessId=$($review.pid)"
if ($owned) {
    if ($owned.Name -notin @('arma3server_x64.exe','arma3_x64.exe') -or !$owned.CommandLine.Contains($reviewProfile)) { throw 'PID is not this review process' }
    Stop-Process -Id $review.pid
    Wait-Process -Id $review.pid -Timeout 10 -ErrorAction SilentlyContinue
}
$reviewTarget = [IO.Path]::GetFullPath($review.target)
$allowed = @(
    'H:\SteamLibrary\steamapps\common\Arma 3\MPMissions\Australia2038_ReviewNative_QA.australia.pbo',
    'H:\SteamLibrary\steamapps\common\Arma 3\Missions\Australia2038_ReviewUI_QA.australia.pbo'
)
if ($reviewTarget -notin $allowed) { throw 'Unexpected review package path' }
if (Test-Path -LiteralPath $reviewTarget) {
    $reviewOriginal = Join-Path $review.run ([IO.Path]::GetFileName($reviewTarget))
    if ((Get-FileHash -LiteralPath $reviewOriginal).Hash -ne (Get-FileHash -LiteralPath $reviewTarget).Hash) { throw 'Review package changed; refusing removal' }
    for ($attempt=0; $attempt -lt 15; $attempt++) {
        try { Remove-Item -LiteralPath $reviewTarget; break }
        catch { if ($attempt -eq 14) { throw }; Start-Sleep -Milliseconds 200 }
    }
}
Write-Output "Review process and temporary mission removed; evidence retained in $($review.run)"
