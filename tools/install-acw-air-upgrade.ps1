param([Parameter(Mandatory=$true)][string]$QaReport)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$report=Get-Content -LiteralPath $QaReport -Raw | ConvertFrom-Json
if(!$report.success -or $report.phase -ne 'airdef'){throw 'A successful airdef engine report is required'}
& node (Join-Path $PSScriptRoot 'verify-acw-air-release.js') $QaReport
if($LASTEXITCODE -ne 0){throw 'Tested source identity does not match release source'}
$buildOutput=& node (Join-Path $PSScriptRoot 'build-acw-host.js') --install --no-zip
if($LASTEXITCODE -ne 0){throw 'Mission build/install failed'}
$backup=Join-Path $root ('backups\air-upgrade-install-'+(Get-Date -Format 'yyyyMMdd-HHmmss'))
$source=Join-Path $root 'dist\acw-air-upgrade\addons'
$targets=@(
 @{Label='game';Path='H:\SteamLibrary\steamapps\common\Arma 3\@BlackFoxBridge\addons'},
 @{Label='project';Path='C:\Users\Admin\Desktop\BlackFoxGroup AI\arma3_mod\@BlackFoxBridge\addons'},
 @{Label='staging';Path=(Join-Path $root 'dist\acw-bridge\@BlackFoxBridge\addons')}
)
$installed=@()
foreach($target in $targets){
 New-Item -ItemType Directory -Force -Path $target.Path | Out-Null
 foreach($file in Get-ChildItem -LiteralPath $source -Filter '*.pbo'){
  $dest=Join-Path $target.Path $file.Name
  if(Test-Path -LiteralPath $dest){$old=Join-Path $backup ($target.Label+'\'+$file.Name);New-Item -ItemType Directory -Force -Path (Split-Path $old) | Out-Null;Copy-Item -LiteralPath $dest -Destination $old}
  Copy-Item -LiteralPath $file.FullName -Destination $dest -Force
  $hash=(Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash
  if($hash -ne (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash){throw ('Checksum mismatch: '+$dest)}
  $installed+=@{Path=$dest;SHA256=$hash}
 }
}
@{InstalledAt=(Get-Date -Format o);QaReport=(Resolve-Path -LiteralPath $QaReport).Path;Backup=$backup;Files=$installed;Mission=(Get-Content (Join-Path $root 'dist\australia-civil-war-host\build-manifest.json') -Raw | ConvertFrom-Json)} | ConvertTo-Json -Depth 12 | Set-Content -Encoding UTF8 (Join-Path $root 'dist\acw-air-upgrade\install-manifest.json')
Write-Output $buildOutput
Write-Output ('Verified addon copies: '+$installed.Count+'; backup: '+$backup)
