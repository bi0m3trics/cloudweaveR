[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$OutputZip)
$ErrorActionPreference='Stop'
$root=(Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$destination=[IO.Path]::GetFullPath($OutputZip)
if(Test-Path -LiteralPath $destination){throw "Output exists: $destination"}
$paths=@(& git -C $root -c core.quotepath=false ls-files --cached --others --exclude-standard) | Sort-Object -Unique
if($LASTEXITCODE -ne 0 -or $paths.Count -eq 0){throw 'Cannot enumerate source files'}
$forbidden='(^|/)([.]git|artifacts|transfer|models?|data|results|[^/]*-library)(/|$)|[.](las|laz|pt|pth|onnx|dll|o|zip|tar[.]gz)$|(^|/)[.]Renviron$|(^|/)[.]env([.]|$)'
foreach($relative in $paths) {
    if($relative -match $forbidden){throw "Generated/private artifact selected: $relative"}
    $file=Get-Item -LiteralPath (Join-Path $root $relative)
    if($file.Length -gt 50MB){throw "Unexpected large source file: $relative"}
    if($file.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Source symlink needs review: $relative"}
}
New-Item -ItemType Directory -Force (Split-Path -Parent $destination) | Out-Null
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip=[IO.Compression.ZipFile]::Open($destination,[IO.Compression.ZipArchiveMode]::Create)
try {
    foreach($relative in $paths) {
        $file=Join-Path $root $relative
        [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,$file,('cloudweaverR/'+($relative -replace '\\','/')),[IO.Compression.CompressionLevel]::Optimal) | Out-Null
    }
} finally {$zip.Dispose()}
$hash=(Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash.ToLowerInvariant()
"$hash  $([IO.Path]::GetFileName($destination))" | Set-Content -LiteralPath "$destination.sha256" -Encoding ASCII
Write-Host "Exported $($paths.Count) source files: $destination"
