# Обновляет комплект HC2 для ноутбука и отправляет его через Tailscale (Taildrop).
# Запускать после каждой пересборки локальных модов (a3mcp_war, bfw_warkit, мост и т. п.) или смены пресета.
#
#   Send-Napf-HC2.cmd                          пресет «Napf v21 WarKit», отправить на desktop-fufhnvp
#   Send-Napf-HC2.cmd -Preset "Napf v22 ..."   другой пресет лаунчера
#   Send-Napf-HC2.cmd -NoSend                  только собрать zip, не отправлять
#
# Что делает: пишет mods.txt в порядке пресета, копирует локальные моды с ПК в local-mods (точная копия),
# сравнивает их с прошлой отправкой по SHA-256, ставит номер версии, упаковывает и отправляет.
# На ноутбуке достаточно снова запустить Start-HC2.cmd: он сам возьмёт самый новый zip из «Загрузок».
param(
    [string]$Preset = 'Napf v21 WarKit',
    [string]$Device = 'desktop-fufhnvp',
    [switch]$NoSend
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$kit = Join-Path $repo 'dist\napf-hc2-laptop'
$zip = Join-Path $repo 'dist\napf-hc2-laptop.zip'
$presetFile = Join-Path $env:LOCALAPPDATA "Arma 3 Launcher\Presets\$Preset.preset2"
if (-not (Test-Path $presetFile)) { throw "Нет пресета лаунчера: $presetFile" }
foreach ($f in 'Start-HC2.ps1', 'Start-HC2.cmd') { if (-not (Test-Path (Join-Path $kit $f))) { throw "В $kit нет $f" } }

$root = (Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\Bohemia Interactive\arma 3' -ErrorAction SilentlyContinue).main
if (-not $root) { $root = 'H:\SteamLibrary\steamapps\common\Arma 3' }

# Прошлые хэши — чтобы показать, что именно изменилось
$hashFile = Join-Path $kit 'local-mods.sha256.json'
$old = @{}
if (Test-Path $hashFile) { (Get-Content $hashFile -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $old[$_.Name] = $_.Value } }

$ids = [regex]::Matches((Get-Content $presetFile -Raw), '<id>([^<]+)</id>') | ForEach-Object { $_.Groups[1].Value }
$lines = @("# $Preset`: порядок модов пресета лаунчера, собрано $(Get-Date -Format 'yyyy-MM-dd HH:mm')",
           '# steam:<номер Workshop>  или  local:<папка в local-mods>')
$localDir = Join-Path $kit 'local-mods'
if (Test-Path $localDir) { Remove-Item $localDir -Recurse -Force }
New-Item -ItemType Directory $localDir | Out-Null
$steamCount = 0
foreach ($i in $ids) {
    if ($i -like 'steam:*') { $lines += $i; $steamCount++; continue }
    if ($i -notlike 'local:*') { continue }
    # В пресете полный путь к папке мода; если его там нет — та же папка в корне Arma.
    $path = $i.Substring(6).TrimEnd('\')
    $leaf = Split-Path $path -Leaf
    $src = if ((Test-Path -LiteralPath $path -PathType Container) -and (Test-Path -LiteralPath (Join-Path $path 'addons'))) { Get-Item -LiteralPath $path }
           else { Get-ChildItem $root -Directory | Where-Object { $_.Name -ieq $leaf } | Select-Object -First 1 }
    if (-not $src) { throw "Локальный мод из пресета не найден: $path (и нет $leaf в $root)" }
    robocopy $src.FullName (Join-Path $localDir $src.Name) /MIR /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "Не удалось скопировать $($src.FullName)" }
    $lines += "local:$($src.Name)"
}
[IO.File]::WriteAllLines((Join-Path $kit 'mods.txt'), $lines, (New-Object Text.UTF8Encoding $false))

# Хэши и список изменений
$new = [ordered]@{}
Get-ChildItem $localDir -Recurse -File | Sort-Object FullName | ForEach-Object {
    $new[$_.FullName.Substring($localDir.Length + 1)] = (Get-FileHash $_.FullName -Algorithm SHA256).Hash
}
$changed = @($new.Keys | Where-Object { $old[$_] -ne $new[$_] }) + @($old.Keys | Where-Object { -not $new.Contains($_) } | ForEach-Object { "$_ (удалён)" })
# Хэши «прошлой отправки» записываются в конце — после того как zip собран и ушёл на ноутбук
# (или собран с -NoSend), иначе неудачная отправка спрятала бы изменения от следующего запуска.

# Номер версии: Start-HC2 на ноутбуке сравнивает его и берёт самый новый zip
$version = Get-Date -Format 'yyyyMMddHHmmss'
Set-Content (Join-Path $kit 'kit-version.txt') $version -Encoding ASCII
Remove-Item (Join-Path $kit 'hc2.par') -ErrorAction SilentlyContinue
if (Test-Path $zip) { Remove-Item $zip }
Compress-Archive -Path (Join-Path $kit '*') -DestinationPath $zip

Write-Host "Комплект $version`: Workshop $steamCount, локальных $(($lines | Where-Object { $_ -like 'local:*' }).Count), zip $([math]::Round((Get-Item $zip).Length / 1MB, 1)) МБ"
if ($changed.Count -and -not $old.Count) { Write-Host "Первая сборка: в комплекте $($new.Count) файлов локальных модов." }
elseif ($changed.Count) {
    Write-Host "Изменилось с прошлой отправки ($($changed.Count)):" -ForegroundColor Yellow
    # PBO и DLL — то, что реально грузит HC; остальное (исходники, README) только счётом
    $main = @($changed | Where-Object { $_ -match '\.(pbo|dll)\b' })
    $main | Select-Object -First 15 | ForEach-Object { Write-Host "  $_" }
    if ($main.Count -gt 15) { Write-Host "  … ещё $($main.Count - 15) pbo/dll" }
    if ($changed.Count -gt $main.Count) { Write-Host "  и $($changed.Count - $main.Count) прочих файлов (исходники, документы)" }
}
else { Write-Host 'Локальные моды не менялись с прошлой отправки.' }

if ($NoSend) { $new | ConvertTo-Json | Set-Content $hashFile -Encoding UTF8; Write-Host "Не отправляю (-NoSend): $zip"; exit 0 }
$ts = 'C:\Program Files\Tailscale\tailscale.exe'
if (-not (Test-Path $ts)) { throw 'Tailscale не найден: перенесите zip на ноутбук вручную.' }
& $ts file cp $zip "${Device}:"
if ($LASTEXITCODE -ne 0) { throw "Taildrop не отправил файл (код $LASTEXITCODE). Ноутбук $Device в сети Tailscale?" }
$new | ConvertTo-Json | Set-Content $hashFile -Encoding UTF8
Write-Host "Отправлено на $Device. На ноутбуке запустите Start-HC2.cmd — он возьмёт новый комплект сам." -ForegroundColor Green
