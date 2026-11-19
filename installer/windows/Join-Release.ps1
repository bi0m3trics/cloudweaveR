[CmdletBinding()]
param(
    [string]$Manifest=(Join-Path $PSScriptRoot 'release-parts.json'),
    [string]$OutputDirectory
)
$ErrorActionPreference='Stop'
$manifestPath=(Resolve-Path -LiteralPath $Manifest).Path
$directory=Split-Path -Parent $manifestPath
$record=Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
if($record.format -ne 'cloudweaver-release-parts-v1' -or @($record.parts).Count -eq 0){throw 'Unsupported release manifest'}
function Assert-LeafName([string]$Name) {
    if([string]::IsNullOrWhiteSpace($Name) -or $Name -ne [IO.Path]::GetFileName($Name) -or $Name -match '[:\\/]' -or $Name -in @('.','..')){throw 'Invalid release filename'}
}
Assert-LeafName $record.archive
if(-not $OutputDirectory){$OutputDirectory=$directory}
$output=[IO.Path]::GetFullPath($OutputDirectory)
New-Item -ItemType Directory -Force $output | Out-Null
$destination=Join-Path $output $record.archive
if(Test-Path -LiteralPath $destination){throw "Output already exists: $destination"}
$partNames=@()
foreach($part in $record.parts) {
    Assert-LeafName $part.name
    if($partNames -contains $part.name){throw 'Duplicate release part'}
    $partNames+=$part.name
    $path=Join-Path $directory $part.name
    if((Get-Item -LiteralPath $path).Length -ne $part.bytes){throw "Wrong part size: $($part.name)"}
    if((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant() -ne $part.sha256){throw "Checksum mismatch: $($part.name)"}
}
$temporary=Join-Path $output ('.joining-'+[guid]::NewGuid().ToString('N')+'.tmp')
$stream=[IO.File]::Open($temporary,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
try {
    foreach($part in $record.parts) {
        Write-Host "Joining $($part.name)"
        $inputStream=[IO.File]::OpenRead((Join-Path $directory $part.name))
        try {$inputStream.CopyTo($stream)} finally {$inputStream.Dispose()}
    }
} catch {
    $stream.Dispose()
    Remove-Item -LiteralPath $temporary -Force
    throw
} finally {$stream.Dispose()}
if((Get-Item -LiteralPath $temporary).Length -ne $record.bytes -or
   (Get-FileHash -LiteralPath $temporary -Algorithm SHA256).Hash.ToLowerInvariant() -ne $record.sha256) {
    Remove-Item -LiteralPath $temporary -Force
    throw 'Reconstructed archive checksum/size mismatch'
}
Move-Item -LiteralPath $temporary -Destination $destination
Write-Host "Verified archive: $destination"
Write-Host 'Extract it, keep payload beside Cloudweaver-Setup.exe, then run the installer.'
