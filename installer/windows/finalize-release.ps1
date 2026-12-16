[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$OutputDirectory, [switch]$Archive, [switch]$ReplaceArchive)
$ErrorActionPreference='Stop'
$root=(Resolve-Path -LiteralPath $OutputDirectory).Path
$version=((Get-Content (Join-Path $root 'release.dcf') | Where-Object {$_ -match '^Version: '}) -replace '^Version: ','').Trim()
$items=@('guides','NEWS.md','release.dcf','cloudweaveR-Setup.exe','runtime.R','README.md','THIRD_PARTY.md','inventory-file.R','segment-files.R','deployment.json','PROVENANCE.json')
foreach($kind in @('runtime','dependencies','package','forest_tls_mls','wui_als')) {
    $index="$kind.tsv"
    $items += $index
    $rows=Import-Csv -LiteralPath (Join-Path $root $index) -Delimiter "`t"
    foreach($asset in ($rows | Select-Object asset,archive_sha -Unique)) {
        $path=Join-Path (Join-Path $root 'assets') $asset.asset
        if((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $asset.archive_sha) {
            throw "Asset checksum mismatch: $path"
        }
    }
}
$hashLines = foreach ($file in Get-ChildItem -LiteralPath $root -File -Recurse | Where-Object { $_.Name -ne 'SHA256SUMS.txt' } | Sort-Object FullName) {
    $relative = $file.FullName.Substring($root.Length + 1).Replace('\','/')
    "{0}  {1}" -f (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant(), $relative
}
$hashLines | Set-Content -LiteralPath (Join-Path $root 'SHA256SUMS.txt') -Encoding ascii
$items += 'SHA256SUMS.txt'
if($Archive) {
    $target=Join-Path (Split-Path -Parent $root) "cloudweaveR-$version-Windows-Setup.zip"
    $paths=$items | ForEach-Object {Join-Path $root $_}
    Compress-Archive -LiteralPath $paths -DestinationPath $target -Force:$ReplaceArchive
    $hash=(Get-FileHash -LiteralPath $target).Hash.ToLowerInvariant()
    "$hash  $([IO.Path]::GetFileName($target))" | Set-Content "$target.sha256" -Encoding ascii
    Write-Host "Verified setup: $target"
}
