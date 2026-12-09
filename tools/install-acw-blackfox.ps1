$ErrorActionPreference='Stop'
$project='C:\Users\Admin\Desktop\BlackFoxGroup AI'
$game='H:\SteamLibrary\steamapps\common\Arma 3'
$source='C:\Users\Admin\Architect War\dist\acw-bridge\@BlackFoxBridge'
$backup=Join-Path 'C:\Users\Admin\Architect War\backups' ('blackfox-bridge-'+(Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Force -Path $backup | Out-Null
foreach($entry in @('arma3_mod\relay.py','arma3_mod\@BlackFoxBridge\addons\blackfox_bridge.pbo')) {
 $from=Join-Path $project $entry
 if(Test-Path -LiteralPath $from){$to=Join-Path $backup $entry;New-Item -ItemType Directory -Force -Path (Split-Path $to) | Out-Null;Copy-Item -LiteralPath $from -Destination $to}
}
$dest=Join-Path $game '@BlackFoxBridge'
New-Item -ItemType Directory -Force -Path (Join-Path $dest 'addons'),(Join-Path $project 'arma3_mod\@BlackFoxBridge\addons') | Out-Null
foreach($file in @('BFBridge_x64.dll','addons\blackfox_bridge.pbo','addons\acw_sensors.pbo')){
 $from=Join-Path $source $file
 foreach($base in @($dest,(Join-Path $project 'arma3_mod\@BlackFoxBridge'))){$to=Join-Path $base $file; if(Test-Path -LiteralPath $to){$old=Join-Path $backup ($(if($base -eq $dest){'game'}else{'project'})+'\'+$file);New-Item -ItemType Directory -Force -Path (Split-Path $old) | Out-Null;Copy-Item -LiteralPath $to -Destination $old};Copy-Item -LiteralPath $from -Destination $to -Force;if((Get-FileHash -Algorithm SHA256 -LiteralPath $from).Hash -ne (Get-FileHash -Algorithm SHA256 -LiteralPath $to).Hash){throw 'Bridge install checksum mismatch'}}
}
Copy-Item -LiteralPath 'C:\Users\Admin\Architect War\bridge\acw-blackfox\relay.py' -Destination (Join-Path $project 'arma3_mod\relay.py') -Force
$python=(Get-Command python.exe).Source
Start-Process -FilePath $python -ArgumentList @('"'+(Join-Path $project 'arma3_mod\relay.py')+'"') -WorkingDirectory $project -WindowStyle Hidden
Write-Output ('Bridge installed; backup: '+$backup)
