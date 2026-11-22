# Install cloudweaverR on Windows

Use the offline Windows deployment for semantic segmentation and tree inventory.
The source repository is for development; cloning it or installing the R source
alone does not supply model weights or the compiled GPU runtime.

## Requirements

- Windows x64 and 64-bit **R 4.6.x**.
- An NVIDIA GPU with a driver compatible with the bundled CUDA runtime, and the
  Microsoft Visual C++ x64 Redistributable. The installer checks GPU execution.
- Disk space for downloaded parts, the reconstructed ZIP, its extracted files,
  and a separate installed copy. The compressed archive is about 3.24 GB.
- Enough host RAM and GPU memory for your clouds. Preprocessing loads the cloud
  in host memory; the point-count limit is not a memory guarantee.

Python, Conda, Rtools, Visual Studio, NVCC, and a CUDA toolkit are not required.
The bundle includes R dependencies, stock Arbor and rlas, both model families,
and Torch/LibTorch. See [runtime details](../installer/windows/README.md).

## Download and reconstruct

1. Sign in to GitHub with an account that has access to
   [bi0m3trics/cloudweaveR](https://github.com/bi0m3trics/cloudweaveR).
2. Open [Releases](https://github.com/bi0m3trics/cloudweaveR/releases) and select
   version **v0.3.3**. If it is not listed, the maintainer has not published the
   prepared release yet; GitHub's automatic source ZIP is not the installer.
3. Download these four assets into the same folder:
   - `cloudweaverR-0.3.3-Windows-Setup.zip.part001`
   - `cloudweaverR-0.3.3-Windows-Setup.zip.part002`
   - `release-parts.json`
   - `Join-Release.ps1`
4. In PowerShell in that folder, run:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Join-Release.ps1
Expand-Archive -LiteralPath .\cloudweaverR-0.3.3-Windows-Setup.zip -DestinationPath .\cloudweaverR-0.3.3-Windows
Set-Location .\cloudweaverR-0.3.3-Windows
.\Cloudweaver-Setup.exe diagnose
.\Cloudweaver-Setup.exe install
```

The joiner verifies each part and the complete archive with SHA-256. The policy
option applies only to that PowerShell process. Keep the entire extracted
folder together, including `payload`, the installer, and example scripts.
If R is not found, append
`--rscript "C:/Program Files/R/R-4.6.0/bin/Rscript.exe"` to the installer command.

Installation is normally per-user without administrator privileges. It writes a
private library under `%LOCALAPPDATA%/cloudweaverR/0.3.3`, checks payload hashes,
loads both models, and runs real GPU checks. Logs are under
`%LOCALAPPDATA%/cloudweaverR/logs`. Do not replace bundled runtime DLLs manually.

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
source("D:/downloads/cloudweaverR-0.3.3-Windows/inventory-file.R")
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
