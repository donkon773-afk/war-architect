param([string]$ServerDirectory = '')
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
if (-not $ServerDirectory) { $ServerDirectory = Join-Path $root 'runtime\toolchain\server' }
$exe = Join-Path $ServerDirectory 'ArmaReforgerServer.exe'
$config = Join-Path $PSScriptRoot 'takistan-download.server.json'
$profileRoot = Join-Path $root 'runtime\takistan-server'
if (-not (Test-Path -LiteralPath $exe)) { throw 'Official Arma Reforger Server is not installed yet' }
if (Get-CimInstance Win32_Process -Filter "Name='ArmaReforgerServer.exe'" | Where-Object { $_.CommandLine -like ('*' + $profileRoot + '*') }) { throw 'This download process is already running' }
New-Item -ItemType Directory -Path $profileRoot -Force | Out-Null
$arguments = @('-config', ('"' + $config + '"'), '-profile', ('"' + $profileRoot + '"'), '-addonDownloadDir', ('"' + $profileRoot + '"'), '-maxFPS', '30', '-noThrow', '-VMErrorMode', 'fatal')
$serverProcess = Start-Process -FilePath $exe -WorkingDirectory $ServerDirectory -ArgumentList $arguments -WindowStyle Hidden -RedirectStandardOutput (Join-Path $profileRoot 'server.stdout.log') -RedirectStandardError (Join-Path $profileRoot 'server.stderr.log') -PassThru
$record = @{ pid = $serverProcess.Id; executable = $exe; profile = $profileRoot; config = $config; purpose = 'Download and verify only Takistan and its dependencies'; public = $false }
$record | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $profileRoot 'process.json') -Encoding utf8
$record | ConvertTo-Json
