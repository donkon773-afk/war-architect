# Live view for a NeroAI BECTI match: the newest bridge log plus the NeroAI/BECTI lines of the newest Arma RPT.
# Run in a terminal:  & '<project>\tools\watch-nero-becti.ps1'      (Ctrl+C closes it)
# Read-only: it only reads control-center\logs\nero-becti-*.stdout.log and %LOCALAPPDATA%\Arma 3\*.rpt.
param([int]$StartKB = 256)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$logs = Join-Path $root 'control-center\logs'
$rptDir = Join-Path $env:LOCALAPPDATA 'Arma 3'
$rptFilter = '\[WA NERO BECTI\]|\[WA BECTI (VCOM|STRIKE|ARTY|AIR|ROLE|AI|REQUISITION)\]|neroOps|bectiNero|NeroOP_fnc_bectiNero'
$state = @{}

function Read-New($path, $key) {
    if (-not $state.ContainsKey($key) -or $state[$key].Path -ne $path) {
        $len = (Get-Item -LiteralPath $path).Length
        $state[$key] = @{ Path = $path; Pos = [Math]::Max(0, $len - $StartKB * 1KB) }
        Write-Host ('--- ' + $key + ': ' + $path) -ForegroundColor DarkGray
    }
    $s = $state[$key]
    $fs = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite')
    try {
        if ($fs.Length -lt $s.Pos) { $s.Pos = 0 }
        $fs.Seek($s.Pos, 'Begin') | Out-Null
        $bytes = New-Object byte[] ($fs.Length - $s.Pos)
        $n = $fs.Read($bytes, 0, $bytes.Length)
        $text = [Text.Encoding]::UTF8.GetString($bytes, 0, $n)
        # keep an unfinished last line for the next pass
        $cut = $text.LastIndexOf("`n")
        if ($cut -lt 0) { return @() }
        $s.Pos += [Text.Encoding]::UTF8.GetByteCount($text.Substring(0, $cut + 1))
        return @($text.Substring(0, $cut).Split("`n") | ForEach-Object { $_.TrimEnd("`r") })
    } finally { $fs.Dispose() }
}

Write-Host 'NeroAI BECTI live logs (bridge + RPT). Ctrl+C to close.' -ForegroundColor Cyan
$otherErrors = 0; $shownErrors = 0
while ($true) {
    $bridge = Get-ChildItem -LiteralPath $logs -Filter 'nero-becti-*.stdout.log' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($bridge) {
        foreach ($line in (Read-New $bridge.FullName 'bridge')) {
            if ($line -match 'failure|FAILED|Error|Unreadable|Dropped') { Write-Host $line -ForegroundColor Red }
            elseif ($line -match 'Wrote directives') { Write-Host $line -ForegroundColor Green }
            elseif ($line -match '^\[\d{4}-') { Write-Host $line -ForegroundColor Yellow }
            else { Write-Host $line -ForegroundColor Gray }
        }
    }
    $rpt = Get-ChildItem -LiteralPath $rptDir -Filter 'Arma3_x64_*.rpt' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($rpt) {
        foreach ($line in (Read-New $rpt.FullName 'rpt')) {
            if ($line -match $rptFilter) {
                $color = 'Cyan'
                if ($line -match 'Error|TIMEOUT|REJECTED|DROPPED|DISABLED|SKIPPED') { $color = 'Red' }
                elseif ($line -match 'APPLIED|READY|REQUEST') { $color = 'Green' }
                Write-Host ('[rpt] ' + $line) -ForegroundColor $color
            } elseif ($line -match 'Error in expression|Error Undefined variable') { $otherErrors++ }
        }
        if ($otherErrors -gt $shownErrors) {
            Write-Host ('[rpt] other script errors in the RPT so far (not from NeroAI): ' + $otherErrors) -ForegroundColor DarkYellow
            $shownErrors = $otherErrors
        }
    }
    Start-Sleep -Seconds 1
}
