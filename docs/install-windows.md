# Installing cloudweaverR on Windows

Download and extract the small Windows Setup ZIP for this release. Run
`Cloudweaver-Setup.exe install` with 64-bit Windows R 4.6.x, a compatible
NVIDIA driver and the Microsoft Visual C++ x64 runtime. For the private
repository, authenticate GitHub CLI with repository read access. For offline
installation, place the component assets in an `assets` folder beside the EXE,
or set `CLOUDWEAVER_ASSET_SOURCE` to a local folder or an HTTPS mirror.

Setup compares SHA-256 hashes before downloading. The R package installs its
matched Torch, Lantern and GPU libraries into a shared per-user cache. Setup
also reuses verified R dependencies, the package and each model independently.
A default 0.3.3 installation is checked automatically. For a nonstandard
previous runtime, set `TORCH_HOME` to its location. Setup validates CUDA
forward and backward operations and both model families before writing
`activate.R`. In a fresh R session run:

```r
source(file.path(Sys.getenv("LOCALAPPDATA"), "cloudweaverR", "0.3.4", "activate.R"))
```

## Installing the runtime from R

After installing the release binary and its matching R torch dependency, use
this in a fresh R session **before** loading torch or cloudweaverR:

```r
source(system.file("windows/runtime.R", package = "cloudweaverR", mustWork = TRUE))
cloudweaver_install_runtime()
library(cloudweaverR)
torch::cuda_is_available()
```

Use the generated activate.R for the complete installer-managed deployment.
`repair` verifies the same hashes and retrieves damaged or missing assets.
Close sessions using the installation before repairing it.
## Semantic segmentation

From the extracted deployment folder:

```powershell
& "C:/Program Files/R/R-4.6.0/bin/Rscript.exe" .\segment-files.R --mls="D:/lidar/forest.laz" --als="D:/lidar/airborne.laz" --output="D:/lidar/results"
```

Either input may be omitted. Use MLS for TLS scans too. Coordinates must be in
meters. The released WUI PointNeXt-S checkpoint uses centered XYZ coordinates in meters. Each 50-meter core uses a 5-meter buffer and an 8,192-point cap. The model adds pred_label and pred_conf. Source intensity is preserved. In RStudio, edit the paths in
`segment-files.R` and source it in a fresh R session.

Forest output fields are `pred_label`, `pred_conf`, `hag`, and `foliage_prob`.
WUI ALS adds `pred_label` and `pred_conf`. Standard LAS attributes
remain. Labels are model class codes, not ASPRS Classification codes.

## Tree inventory in RStudio

Start a fresh R session, then use the extracted bundle's wrapper:

```r
source("D:/downloads/cloudweaverR-0.3.4-Windows/inventory-file.R")
p <- cloudweaverR::cloudweaver_arbor_parameters()
p$qsm$ransac_tolerance <- 0.01  # DBH fit tolerance cap in meters
p$qsm$min_measurable_radius <- 0.005
result <- inventory_laz_file(
  input = "D:/lidar/forest.laz",
  output_dir = "D:/lidar/inventory",
  plot_center = NULL,         # whole crop
  edge_buffer = 1,            # exclude stems within 1 meter of scan edge
  min_dbh = 0.01,             # 1 cm, measured at 1.37 meters
  arbor_params = p,
  verbose = TRUE
)
print(result$trees)
```

Inventory adds `treeID`: Arbor's woody instances extended to connected foliage
by CloudWeaver. `foliage_prob` is CloudWeaver's semantic foliage probability,
not Arbor's likelihood or confidence in the instance assignment. Other
diagnostics are in sidecars. The DBH tolerance does not change native QSM volume
fitting; an accepted measured tree can have unavailable volume. See the
[inventory guide](arbor-integration.md), [maintained adapters](arbor-compatibility.md),
and [LO-03 validation](lo03-final-validation.md).

## Updating and support

The bundle pins stock Arbor 1.1.5 and rlas 1.9.5. Do not independently upgrade
the private runtime without checking the adapter compatibility guide. For an
interrupted installation, close R sessions using this release and run
`.\Cloudweaver-Setup.exe repair`. Report the installer log, R version, GPU,
and driver in a [repository issue](https://github.com/bi0m3trics/cloudweaveR/issues).
