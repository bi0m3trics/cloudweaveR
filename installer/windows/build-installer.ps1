[CmdletBinding()]
param(
    [string]$RExe,
    [string]$OutputDirectory,
    [switch]$SkipArchive,
    [Parameter(Mandatory=$true)][string]$ForestCheckpoint,
    [Parameter(Mandatory=$true)][Alias("DalesCheckpoint")][string]$WuiCheckpoint
)
$ErrorActionPreference = 'Stop'
$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$repositoryRoot = (Resolve-Path (Join-Path $scriptRoot '../..')).Path
$version = ((Get-Content (Join-Path $repositoryRoot 'DESCRIPTION') | Where-Object { $_ -match '^Version:' }) -replace '^Version:\s*','').Trim()
if (-not $OutputDirectory) { $OutputDirectory = Join-Path $repositoryRoot "artifacts/releases/$version/windows" }
$arborSource = Join-Path $repositoryRoot 'tools/upstream/arbor_1.1.5.tar.gz'
if (-not (Test-Path -LiteralPath $arborSource -PathType Leaf)) { throw 'Supply the matching Arbor source archive in tools/upstream before bundling its binary; see docs/source-install.md.' }
$rlasSource = Join-Path $repositoryRoot 'tools/upstream/rlas_1.9.5.tar.gz'
if (-not (Test-Path -LiteralPath $rlasSource -PathType Leaf)) { throw 'Supply matching rlas source in tools/upstream before building.' }
$outputRoot = [IO.Path]::GetFullPath($OutputDirectory)
if ((Test-Path -LiteralPath $outputRoot) -and (Get-ChildItem -LiteralPath $outputRoot -Force | Select-Object -First 1)) {
    throw 'Choose a new or empty output directory; existing releases are never deleted.'
}
foreach ($checkpoint in @($ForestCheckpoint,$WuiCheckpoint)) {
    if (-not (Test-Path -LiteralPath $checkpoint -PathType Leaf)) { throw "Missing checkpoint: $checkpoint" }
}
if (-not $RExe) {
    $candidate = Get-ChildItem 'C:/Program Files/R/R-*/bin/R.exe' | Sort-Object FullName -Descending | Select-Object -First 1
    if ($candidate) { $RExe = $candidate.FullName }
}
if (-not $RExe) { throw 'Supply -RExe with the tested 64-bit R.exe path.' }
$rscript = Join-Path (Split-Path -Parent $RExe) 'Rscript.exe'
$payloadRoot = Join-Path $outputRoot 'payload'
New-Item -ItemType Directory -Force $outputRoot,$payloadRoot | Out-Null
$buildRoot = Join-Path ([IO.Path]::GetTempPath()) ('cloudweaver-release-' + [guid]::NewGuid().ToString('N'))
$library = Join-Path $buildRoot 'library'
New-Item -ItemType Directory -Force $buildRoot,$library | Out-Null
Push-Location $repositoryRoot
try {
    & $rscript tools/record-runtime.R
    if ($LASTEXITCODE -ne 0) { throw 'CUDA runtime inspection failed.' }
} finally { Pop-Location }
# Stage only source components. R CMD build otherwise recursively examines old
# private R libraries and multi-gigabyte deployment artifacts before exclusions.
$sourceRoot = Join-Path $buildRoot 'cloudweaverR'
New-Item -ItemType Directory $sourceRoot | Out-Null
foreach ($name in @('DESCRIPTION','NAMESPACE','LICENSE','README.md','NEWS.md','THIRD_PARTY.md','.Rbuildignore','reference-config.yaml')) {
    Copy-Item -LiteralPath (Join-Path $repositoryRoot $name) -Destination $sourceRoot
}
function Copy-PackageSources([string]$From,[string]$To) {
    New-Item -ItemType Directory -Force $To | Out-Null
    foreach ($item in Get-ChildItem -LiteralPath $From -Force) {
        if ($item.PSIsContainer) {
            if ($item.Name -in @('build','build-cpu','build-cuda','checkpoints','arbor-integration','rlas-integration','upstream','.git','bin','obj')) { continue }
            Copy-PackageSources $item.FullName (Join-Path $To $item.Name)
        } elseif ($item.Extension -ne '.o' -and $item.Name -ne 'cloudweaverR.dll') {
            Copy-Item -LiteralPath $item.FullName -Destination $To
        }
    }
}
foreach ($name in @('R','src','inst','man','tests','examples','tools','docs','native','installer')) {
    Copy-PackageSources (Join-Path $repositoryRoot $name) (Join-Path $sourceRoot $name)
}
Push-Location $buildRoot
try {
    & $RExe CMD build $sourceRoot
    if ($LASTEXITCODE -ne 0) { throw 'Source package build failed.' }
    $source = Join-Path $buildRoot "cloudweaverR_$version.tar.gz"
    & $RExe CMD INSTALL --build --preclean "--library=$library" $source
    if ($LASTEXITCODE -ne 0) { throw 'Windows binary package build failed.' }
    $binary = Join-Path $buildRoot "cloudweaverR_$version.zip"
    if (-not (Test-Path -LiteralPath $binary)) { throw 'Windows binary not produced.' }
    Copy-Item -LiteralPath $binary -Destination $payloadRoot
    Copy-Item -LiteralPath $source -Destination $outputRoot
} finally { Pop-Location }
& $rscript (Join-Path $repositoryRoot 'tools/prepare-deployment.R') $repositoryRoot $payloadRoot $library $ForestCheckpoint $WuiCheckpoint
if ($LASTEXITCODE -ne 0) { throw 'Offline dependency/model staging failed.' }
$compiler = 'C:/Windows/Microsoft.NET/Framework64/v4.0.30319/csc.exe'
$project = Join-Path $scriptRoot 'Cloudweaver.Setup'
$setup = Join-Path $outputRoot 'Cloudweaver-Setup.exe'
& $compiler /nologo /optimize+ /target:exe /platform:x64 "/out:$setup" `
    "/win32manifest:$(Join-Path $project 'app.manifest')" `
    "/resource:$(Join-Path $project 'bootstrap.R'),Cloudweaver.Setup.bootstrap.R" `
    (Join-Path $project 'Program.cs')
if ($LASTEXITCODE -ne 0) { throw 'Installer compilation failed.' }
Copy-Item -LiteralPath (Join-Path $scriptRoot 'README.md') -Destination (Join-Path $outputRoot 'README.md')
Copy-Item -LiteralPath (Join-Path $repositoryRoot 'examples/segment-files.R') -Destination $outputRoot
Copy-Item -LiteralPath (Join-Path $repositoryRoot 'examples/inventory-file.R') -Destination $outputRoot
Copy-Item -LiteralPath (Join-Path $repositoryRoot 'tools/upstream') -Destination $outputRoot -Recurse
Copy-Item -LiteralPath (Join-Path $repositoryRoot 'docs') -Destination $outputRoot -Recurse
Copy-Item -LiteralPath (Join-Path $repositoryRoot 'THIRD_PARTY.md') -Destination $outputRoot
$payloadFiles = @(Get-ChildItem -LiteralPath $payloadRoot -File -Recurse)
$records = foreach ($file in $payloadFiles) {
    $relative = $file.FullName.Substring($payloadRoot.Length).TrimStart('\','/') -replace '\\','/'
    [pscustomobject]@{file=$relative;sha256=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant();bytes=$file.Length}
}
$records | ForEach-Object { "$($_.sha256)  $($_.file)" } | Set-Content -LiteralPath (Join-Path $payloadRoot 'SHA256SUMS.txt') -Encoding UTF8
$manifest = [ordered]@{product='cloudweaverR Windows Setup';version=$version;offline=$true;python_required=$false;payload=$records}
$manifest | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $outputRoot 'artifacts.json') -Encoding UTF8
if ($SkipArchive) { Write-Host "Build validation library: $library"; return }
$zip = Join-Path (Split-Path -Parent $outputRoot) "cloudweaverR-$version-Windows-Setup.zip"
if (Test-Path -LiteralPath $zip) { throw "Archive already exists: $zip" }
Add-Type -AssemblyName System.IO.Compression.FileSystem
[IO.Compression.ZipFile]::CreateFromDirectory($outputRoot,$zip,[IO.Compression.CompressionLevel]::Optimal,$false)
$sum = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant()
"$sum  $([IO.Path]::GetFileName($zip))" | Set-Content -LiteralPath "$zip.sha256" -Encoding ASCII
Write-Host "Built $setup"
Write-Host "Bundle $zip"
Write-Host "Build validation library: $library"
