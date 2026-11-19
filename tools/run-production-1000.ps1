param(
    [int]$TargetEpoch = 1000,
    [int]$Horizon = 2000
)

$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
$rscript = "C:\Program Files\R\R-4.6.0\bin\Rscript.exe"
$work = "E:\lidar_temp\cloudweaverR-work"

$env:TORCH_HOME = "E:\lidar_temp\DALESObjects\R-library"
$env:R_LIBS = @(
    "$repo\.final-library",
    "E:\lidar_temp\DALESObjects\R-library",
    "C:\Users\ajsm\AppData\Local\R\win-library\4.6"
) -join ";"
$env:Path = "E:\lidar_temp\DALESObjects\R-library\lib;" + $env:Path

Set-Location -LiteralPath $repo

& $rscript "tools\production-long-run.R" `
    forest `
    "$work\forest-eigen7-100\crops\datasets.rds" `
    "$work\forest-production-2000h" `
    $TargetEpoch `
    $Horizon
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

& $rscript "tools\production-long-run.R" `
    dales `
    "$work\dales-eigen13-100\crops\datasets.rds" `
    "$work\dales-production-2000h" `
    $TargetEpoch `
    $Horizon
exit $LASTEXITCODE
