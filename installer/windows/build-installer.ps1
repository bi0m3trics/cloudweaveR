[CmdletBinding()]
param(
    [string]$RExe,
    [string]$OutputDirectory,
    [switch]$SkipArchive,
    [string]$PreparedPayload,
    [string]$ForestCheckpoint,
    [Alias("DalesCheckpoint")][string]$WuiCheckpoint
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
if (!$PreparedPayload) { foreach ($checkpoint in @($ForestCheckpoint,$WuiCheckpoint)) {
    if (-not (Test-Path -LiteralPath $checkpoint -PathType Leaf)) { throw "Missing checkpoint: $checkpoint" }
}
}
if (-not $RExe) {
    $candidate = Get-ChildItem 'C:/Program Files/R/R-*/bin/R.exe' | Sort-Object FullName -Descending | Select-Object -First 1
    if ($candidate) { $RExe = $candidate.FullName }
}
if (-not $RExe) { throw 'Supply -RExe with the tested 64-bit R.exe path.' }
$rscript = Join-Path (Split-Path -Parent $RExe) 'Rscript.exe'
$payloadRoot = Join-Path ([IO.Path]::GetTempPath()) ('cloudweaver-components-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $outputRoot,$payloadRoot | Out-Null
$buildRoot = Join-Path ([IO.Path]::GetTempPath()) ('cloudweaver-release-' + [guid]::NewGuid().ToString('N'))
$library = Join-Path $buildRoot 'library'
New-Item -ItemType Directory -Force $buildRoot,$library | Out-Null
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
if ($PreparedPayload) {
    $payloadRoot = (Resolve-Path -LiteralPath $PreparedPayload).Path
} else {
    # Staging uses the maintainer's installed cloudweaverR and validated dependencies.
    & $rscript (Join-Path $repositoryRoot 'tools/prepare-deployment.R') $repositoryRoot $payloadRoot $library $ForestCheckpoint $WuiCheckpoint
    if ($LASTEXITCODE -ne 0) { throw 'Staging tested dependencies, runtime and checkpoints failed.' }
}
$deployment = Get-Content -Raw (Join-Path $payloadRoot 'deployment.json') | ConvertFrom-Json
& python (Join-Path $scriptRoot 'component-assets.py') $payloadRoot $outputRoot
if ($LASTEXITCODE -ne 0) { throw 'Component build failed.' }
$packageWindows = Join-Path $sourceRoot 'inst/windows'
$release = @("Version: $version", "Tag: v$version", "R-Series: $($deployment.r_series)", "Torch: $($deployment.torch)")
$release | Set-Content (Join-Path $outputRoot 'release.dcf') -Encoding ascii
foreach ($name in @('runtime.tsv','release.dcf')) { Copy-Item (Join-Path $outputRoot $name) $packageWindows -Force }
Push-Location $buildRoot
try {
    & $RExe CMD build $sourceRoot
    if ($LASTEXITCODE -ne 0) { throw 'Source package build failed.' }
    $source = Join-Path $buildRoot "cloudweaverR_$version.tar.gz"
    & $RExe CMD INSTALL --build --preclean "--library=$library" $source
    if ($LASTEXITCODE -ne 0) { throw 'Windows binary package build failed.' }
    $binary = Join-Path $buildRoot "cloudweaverR_$version.zip"
    if (-not (Test-Path -LiteralPath $binary)) { throw 'Windows binary not produced.' }
    Copy-Item -LiteralPath $source -Destination (Join-Path $outputRoot 'assets')
    & python (Join-Path $scriptRoot 'component-assets.py') $payloadRoot $outputRoot --binary $binary
    if ($LASTEXITCODE -ne 0) { throw 'Binary indexing failed.' }
} finally { Pop-Location }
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
Copy-Item (Join-Path $packageWindows 'runtime.R') $outputRoot
Copy-Item (Join-Path $repositoryRoot 'THIRD_PARTY.md') $outputRoot
Copy-Item -LiteralPath $arborSource,$rlasSource -Destination (Join-Path $outputRoot 'assets')
& (Join-Path $scriptRoot 'finalize-release.ps1') -OutputDirectory $outputRoot -Archive:(!$SkipArchive)
