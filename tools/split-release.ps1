[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$Archive,
    [Parameter(Mandatory=$true)][string]$OutputDirectory,
    [ValidateRange(1,1900)][int]$PartSizeMiB=1800
)
$ErrorActionPreference='Stop'
$source=(Resolve-Path -LiteralPath $Archive).Path
$output=[IO.Path]::GetFullPath($OutputDirectory)
New-Item -ItemType Directory -Force $output | Out-Null
$manifestPath=Join-Path $output 'release-parts.json'
if(Test-Path -LiteralPath $manifestPath){throw 'Release manifest already exists; choose a new directory.'}
$name=[IO.Path]::GetFileName($source)
$limit=[long]$PartSizeMiB*1024*1024
$buffer=New-Object byte[] (8*1024*1024)
$inputStream=[IO.File]::OpenRead($source)
$parts=@();$index=0
try {
    while($inputStream.Position -lt $inputStream.Length) {
        $index++
        $partName=('{0}.part{1:D3}' -f $name,$index)
        $partPath=Join-Path $output $partName
        $part=[IO.File]::Open($partPath,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
        $written=[long]0
        try {
            while($written -lt $limit) {
                $want=[int][Math]::Min([long]$buffer.Length,$limit-$written)
                $count=$inputStream.Read($buffer,0,$want)
                if($count -eq 0){break}
                $part.Write($buffer,0,$count);$written+=$count
            }
        } finally {$part.Dispose()}
        $parts+=[ordered]@{name=$partName;bytes=$written;sha256=(Get-FileHash -LiteralPath $partPath -Algorithm SHA256).Hash.ToLowerInvariant()}
    }
} finally {$inputStream.Dispose()}
[ordered]@{
    format='cloudweaver-release-parts-v1'
    archive=$name
    bytes=(Get-Item -LiteralPath $source).Length
    sha256=(Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash.ToLowerInvariant()
    parts=@($parts)
} | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
Write-Host "Prepared $($parts.Count) release parts in $output"
