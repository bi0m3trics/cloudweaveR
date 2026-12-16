[CmdletBinding()]
param(
    [string]$RExe,
    [string]$OutputDirectory,
    [switch]$SkipArchive,
    [switch]$Offline,
    [string]$PreparedPayload,
    [string]$RuntimeComponents,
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
$payloadRoot = Join-Path ([IO.Path]::GetTempPath()) ('cloudweaveR-components-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $outputRoot,$payloadRoot | Out-Null
$buildRoot = Join-Path ([IO.Path]::GetTempPath()) ('cloudweaveR-release-' + [guid]::NewGuid().ToString('N'))
$library = Join-Path $buildRoot 'library'
New-Item -ItemType Directory -Force $buildRoot,$library | Out-Null
# Stage only source components. R CMD build otherwise recursively examines old
# private R libraries and multi-gigabyte deployment artifacts before exclusions.
$sourceRoot = Join-Path $buildRoot 'cloudweaveR'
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
        } elseif ($item.Extension -notin @('.las','.laz','.pth','.pt','.o') -and $item.Name -ne 'cloudweaveR.dll') {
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
    # Staging uses the maintainer's installed cloudweaveR and validated dependencies.
    & $rscript (Join-Path $repositoryRoot 'tools/prepare-deployment.R') $repositoryRoot $payloadRoot $library $ForestCheckpoint $WuiCheckpoint
    if ($LASTEXITCODE -ne 0) { throw 'Staging tested dependencies, runtime and checkpoints failed.' }
}
$deployment = Get-Content -Raw (Join-Path $payloadRoot 'deployment.json') | ConvertFrom-Json
if ($deployment.package -ne $version -or $deployment.torch -ne '0.17.0' -or $deployment.libtorch -ne '2.8.0+cu128') {
    throw 'Prepared deployment does not match this package version and pinned Torch stack.'
}
Copy-Item -LiteralPath (Join-Path $payloadRoot 'deployment.json') -Destination $outputRoot
$componentArgs = @()
if ($RuntimeComponents) {
    foreach ($kind in @('dependencies','runtime')) {
        $index = Join-Path $RuntimeComponents "$kind.tsv"
        $assetsDir = Join-Path $outputRoot 'assets'
        New-Item -ItemType Directory -Force $assetsDir | Out-Null
        foreach ($asset in (Import-Csv $index -Delimiter "`t" | Select-Object asset,archive_sha -Unique)) {
            $file = Join-Path (Join-Path $RuntimeComponents 'assets') $asset.asset
            if ((Get-FileHash $file).Hash -ne $asset.archive_sha) { throw "Invalid component $file" }
            Copy-Item -LiteralPath $file -Destination $assetsDir
        }
        Copy-Item -LiteralPath $index -Destination $outputRoot
    }
    $componentArgs += '--models-only'
}
& python (Join-Path $scriptRoot 'component-assets.py') $payloadRoot $outputRoot @componentArgs
if ($LASTEXITCODE -ne 0) { throw 'Component build failed.' }
$packageWindows = Join-Path $sourceRoot 'inst/windows'
$release = @("Version: $version", "Tag: v$version", "R-Series: $($deployment.r_series)", "Torch: $($deployment.torch)")
$release | Set-Content (Join-Path $outputRoot 'release.dcf') -Encoding ascii
foreach ($name in @('runtime.tsv','release.dcf')) { Copy-Item (Join-Path $outputRoot $name) $packageWindows -Force }
$guides = Join-Path $sourceRoot 'inst/guides'
New-Item -ItemType Directory -Force $guides | Out-Null
Copy-Item (Join-Path $repositoryRoot 'docs/*.md') $guides
Copy-Item $guides (Join-Path $outputRoot 'guides') -Recurse
Copy-Item (Join-Path $repositoryRoot 'NEWS.md') $outputRoot
Push-Location $buildRoot
try {
    & $RExe CMD build $sourceRoot
    if ($LASTEXITCODE -ne 0) { throw 'Source package build failed.' }
    $source = Join-Path $buildRoot "cloudweaveR_$version.tar.gz"
    # Keep the distributable source tarball free of precompiled executables.
    # Add the verified MSVC/CUDA DLL only to a separate binary-package source.
    $binaryParent = Join-Path $buildRoot 'binary-source'
    New-Item -ItemType Directory -Force $binaryParent | Out-Null
    & $rscript -e 'a<-commandArgs(TRUE);utils::untar(a[1],exdir=a[2])' $source $binaryParent
    if ($LASTEXITCODE -ne 0) { throw 'Could not prepare clean binary-package source.' }
    $binarySource = Join-Path $binaryParent 'cloudweaveR'
    $nativeDestination = Join-Path $binarySource 'inst/native/win-x64'
    New-Item -ItemType Directory -Force $nativeDestination | Out-Null
    Copy-Item -LiteralPath (Join-Path $sourceRoot 'inst/native/win-x64/pointnext_native.dll') -Destination $nativeDestination
    & $RExe CMD INSTALL --build --preclean "--library=$library" $binarySource
    if ($LASTEXITCODE -ne 0) { throw 'Windows binary package build failed.' }
    $binary = Join-Path $buildRoot "cloudweaveR_$version.zip"
    if (-not (Test-Path -LiteralPath $binary)) { throw 'Windows binary not produced.' }
    Copy-Item -LiteralPath $source -Destination (Join-Path $outputRoot 'assets')
    & python (Join-Path $scriptRoot 'component-assets.py') $payloadRoot $outputRoot --binary $binary
    if ($LASTEXITCODE -ne 0) { throw 'Binary indexing failed.' }
} finally { Pop-Location }
$compiler = 'C:/Windows/Microsoft.NET/Framework64/v4.0.30319/csc.exe'
$project = Join-Path $scriptRoot 'cloudweaveR.Setup'
$setup = Join-Path $outputRoot 'cloudweaveR-Setup.exe'
& $compiler /nologo /optimize+ /target:exe /platform:x64 "/out:$setup" `
    "/win32manifest:$(Join-Path $project 'app.manifest')" `
    "/resource:$(Join-Path $project 'bootstrap.R'),cloudweaveR.Setup.bootstrap.R" `
    (Join-Path $project 'Program.cs')
if ($LASTEXITCODE -ne 0) { throw 'Installer compilation failed.' }
Copy-Item -LiteralPath (Join-Path $scriptRoot 'README.md') -Destination (Join-Path $outputRoot 'README.md')
Copy-Item -LiteralPath (Join-Path $repositoryRoot 'examples/segment-files.R') -Destination $outputRoot
Copy-Item -LiteralPath (Join-Path $repositoryRoot 'examples/inventory-file.R') -Destination $outputRoot
Copy-Item (Join-Path $packageWindows 'runtime.R') $outputRoot
Copy-Item (Join-Path $repositoryRoot 'THIRD_PARTY.md') $outputRoot
Copy-Item -LiteralPath $arborSource,$rlasSource -Destination (Join-Path $outputRoot 'assets')
$provenance = [ordered]@{
    version = $version
    git_head = (& git -C $repositoryRoot rev-parse HEAD)
    git_dirty = [bool](& git -C $repositoryRoot status --porcelain)
    built_utc = [DateTime]::UtcNow.ToString('o')
    source_archive_sha256 = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash.ToLowerInvariant()
    binary_package_sha256 = (Get-FileHash -LiteralPath $binary -Algorithm SHA256).Hash.ToLowerInvariant()
    native_backend_sha256 = (Get-FileHash -LiteralPath (Join-Path $sourceRoot 'inst/native/win-x64/pointnext_native.dll') -Algorithm SHA256).Hash.ToLowerInvariant()
    runtime_reused_components = [bool]$RuntimeComponents
    validation = 'Build completed; inspect installation.json from target setup tests. Compiled architectures do not certify other GPUs.'
}
$provenance | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $outputRoot 'PROVENANCE.json') -Encoding utf8
& (Join-Path $scriptRoot 'finalize-release.ps1') -OutputDirectory $outputRoot -Archive:(!$SkipArchive)

if ($Offline) {
    & python (Join-Path $scriptRoot 'offline-zip.py') $outputRoot (Join-Path $repositoryRoot 'artifacts/offline') $version
    if ($LASTEXITCODE -ne 0) { throw 'Offline ZIP build failed.' }
}
