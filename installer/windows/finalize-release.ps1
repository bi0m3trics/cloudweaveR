[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$OutputDirectory,[switch]$Archive,[switch]$ReplaceArchive)
$ErrorActionPreference='Stop'
$outputRoot=(Resolve-Path -LiteralPath $OutputDirectory).Path
$payloadRoot=Join-Path $outputRoot 'payload'
$deployment=Get-Content -LiteralPath (Join-Path $payloadRoot 'deployment.json') -Raw | ConvertFrom-Json
$version=$deployment.package
$sumPath=Join-Path $payloadRoot 'SHA256SUMS.txt'
$records=foreach($file in Get-ChildItem -LiteralPath $payloadRoot -Recurse -File) {
 if($file.FullName -eq $sumPath){continue}
 $relative=$file.FullName.Substring($payloadRoot.Length).TrimStart('\','/') -replace '\\','/'
 [pscustomobject]@{file=$relative;sha256=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant();bytes=$file.Length}
}
$records | ForEach-Object {"$($_.sha256)  $($_.file)"} | Set-Content -LiteralPath $sumPath -Encoding UTF8
[ordered]@{product='cloudweaverR Windows Setup';version=$version;offline=$true;python_required=$false;payload=@($records)} |
 ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $outputRoot 'artifacts.json') -Encoding UTF8
if($Archive) {
 $zip=Join-Path (Split-Path -Parent $outputRoot) "cloudweaverR-$version-Windows-Setup.zip"
 if(Test-Path -LiteralPath $zip){
  if(-not $ReplaceArchive){throw "Archive exists: $zip"}
  # Only the explicitly named generated archive is replaced; no recursive deletion.
  Remove-Item -LiteralPath $zip -Force
 }
 Add-Type -AssemblyName System.IO.Compression.FileSystem
 [IO.Compression.ZipFile]::CreateFromDirectory($outputRoot,$zip,[IO.Compression.CompressionLevel]::Optimal,$false)
 $hash=(Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
 "$hash  $([IO.Path]::GetFileName($zip))" | Set-Content -LiteralPath "$zip.sha256" -Encoding ASCII
 Write-Host "Bundle $zip"
}
