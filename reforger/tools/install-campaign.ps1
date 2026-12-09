param(
    [string]$AddonsDirectory = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'My Games\ArmaReforger\addons'),
    [ValidateSet('addon','takistan','compat-core','compat-wcs','compat-rhs')][string[]]$Packages = @('addon','takistan','compat-core','compat-wcs','compat-rhs')
)
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$targetRoot = [IO.Path]::GetFullPath($AddonsDirectory)
New-Item -ItemType Directory -Path $targetRoot -Force | Out-Null
$ownedPackages = @(
    @{Source='addon';Name='FracturedFrontier2038_AAF0382038000001';Guid='AAF0382038000001'},
    @{Source='takistan';Name='FracturedFrontier2038Takistan_AAF0382038000002';Guid='AAF0382038000002'},
    @{Source='compat-core';Name='FracturedFrontierCompatCore_AAF0382038000003';Guid='AAF0382038000003'},
    @{Source='compat-wcs';Name='FracturedFrontierCompatWCS_AAF0382038000004';Guid='AAF0382038000004'},
    @{Source='compat-rhs';Name='FracturedFrontierCompatRHS_AAF0382038000005';Guid='AAF0382038000005'}
)
function Assert-NoLinks([string]$Directory) {
    if((Get-Item -LiteralPath $Directory -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw ('Refusing addon junction: '+$Directory) }
    foreach($entry in Get-ChildItem -LiteralPath $Directory -Force -Recurse) {
        if($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw ('Refusing nested addon junction: '+$entry.FullName) }
    }
}
function Verify-Tree([string]$Source, [string]$Destination) {
    foreach($file in Get-ChildItem -LiteralPath $Source -File -Recurse -Force) {
        $relative = $file.FullName.Substring($Source.Length).TrimStart('\')
        if($relative -match '^(\.cache|\.git)\\') { continue }
        $copied = Join-Path $Destination $relative
        if(-not (Test-Path -LiteralPath $copied -PathType Leaf) -or (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $copied -Algorithm SHA256).Hash) { throw ('Copied file differs: '+$relative) }
    }
}
foreach($package in $ownedPackages | Where-Object { $_.Source -in $Packages }) {
    $source = Join-Path $root $package.Source
    & node (Join-Path $PSScriptRoot 'asset-build-rdb.js') $package.Source | Out-Null
    if($LASTEXITCODE -ne 0) { throw 'Resource index build failed' }
    $target = [IO.Path]::GetFullPath((Join-Path $targetRoot $package.Name))
    if([IO.Path]::GetDirectoryName($target) -ne $targetRoot) { throw 'Unexpected target directory' }
    Assert-NoLinks $source
    if(Test-Path -LiteralPath $target) {
        Assert-NoLinks $target
        $project = Get-Content -LiteralPath (Join-Path $target 'addon.gproj') -Raw
        if($project -notmatch ('GUID\s+"'+$package.Guid+'"')) { throw 'Target contains another addon; refusing replacement' }
        $backup = Join-Path $root ('runtime\install-backups\'+(Get-Date -Format 'yyyyMMdd-HHmmss-fff')+'-'+[guid]::NewGuid().ToString('N')+'\'+$package.Name)
        New-Item -ItemType Directory -Path ([IO.Path]::GetDirectoryName($backup)) -Force | Out-Null
        Copy-Item -LiteralPath $target -Destination $backup -Recurse
        Verify-Tree $target $backup
    }
    $staged = [IO.Path]::GetFullPath((Join-Path $targetRoot ('.ff-install-'+$package.Guid+'-'+[guid]::NewGuid().ToString('N'))))
    if([IO.Path]::GetDirectoryName($staged) -ne $targetRoot) { throw 'Unexpected staging directory' }
    New-Item -ItemType Directory -Path $staged | Out-Null
    try {
        foreach($entry in Get-ChildItem -LiteralPath $source -Force) {
            if($entry.Name -in @('.cache','.git')) { continue }
            Copy-Item -LiteralPath $entry.FullName -Destination $staged -Recurse -Force
        }
        Verify-Tree $source $staged
        $hashes = @{}
        foreach($file in Get-ChildItem -LiteralPath $staged -File -Recurse -Force) {
            $relative = $file.FullName.Substring($staged.Length).TrimStart('\').Replace('\','/')
            $hashes[$relative] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
        }
        $version = '0.4.1'; if($package.Source -eq 'addon') { $version = '0.4.2' } elseif($package.Source.StartsWith('compat-')) { $version = '0.1.0' }
        [IO.File]::WriteAllText((Join-Path $staged 'own-install-manifest.json'), (@{id=$package.Guid;version=$version;source=$package.Source;installedAt=(Get-Date).ToString('o');sha256=$hashes}|ConvertTo-Json -Depth 4),[Text.UTF8Encoding]::new($false))
        # Exact owned child paths were checked above; a verified backup exists.
        # Replace the tree so obsolete files cannot survive an update.
        if(Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Recurse -Force }
        Move-Item -LiteralPath $staged -Destination $target
        Verify-Tree $source $target
    } finally {
        if(Test-Path -LiteralPath $staged) { Assert-NoLinks $staged; Remove-Item -LiteralPath $staged -Recurse -Force }
    }
    Write-Output ('Installed and verified: '+$target)
}
