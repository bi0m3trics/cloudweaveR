# cloudweaverR 0.3.1 — Windows deployment

This bundle contains the Windows R package, both semantic models, the tested
R dependencies, the Torch/Lantern CUDA runtime, source code, documentation,
and `segment-files.R`. Installation does not download packages or train models.

## Receiving computer

- Windows x64 and **64-bit R 4.6.x**. This binary bundle checks the R series.
- An NVIDIA GPU and compatible NVIDIA driver; Microsoft Visual C++ x64 runtime.
- Sufficient disk space for the extracted bundle, a second installed copy,
  and prediction work files. The bundled GPU runtime is several GB.
- Enough host RAM for the input cloud. Preprocessing loads the cloud in memory.
  The June 33-million-point MLS example was tested on the development workstation;
  a point-count guard does not guarantee that a smaller computer has enough RAM.

Python, Conda, Rtools, MSVC, NVCC, CMake and a CUDA toolkit are not required.
The tested stack is R torch 0.17.0 and LibTorch 2.8.0+cu128. Runtime DLLs are
private to this installation; do not substitute DLLs from a toolkit directory.

## Install

Extract the entire ZIP. Keep `payload` and `segment-files.R` beside the EXE.
Run from the extracted directory in PowerShell:

```powershell
.\Cloudweaver-Setup.exe diagnose
.\Cloudweaver-Setup.exe install
```

If R is not found, add `--rscript "C:/Program Files/R/R-4.6.0/bin/Rscript.exe"`.
The installer verifies all payload hashes, installs into
`%LOCALAPPDATA%/cloudweaverR/0.3.1`, runs native GPU forward/gradient and
convolution checks, and loads both models. It does not overwrite your usual
R package library. Logs are under `%LOCALAPPDATA%/cloudweaverR/logs`.
Close R sessions using this release before running `repair` after an interrupted
installation. `CLOUDWEAVER_INSTALL_ROOT` can select a different install parent.

## Segment files

```powershell
Rscript.exe .\segment-files.R --mls="D:/lidar/forest.laz" --als="D:/lidar/airborne.laz" --output="D:/lidar/results"
```

Either input is optional. If Rscript is not on PATH, use its full path with
PowerShell's `&` call operator. In RStudio, edit the three paths at the top of
the script and Source it. Or load the functions and call them:

```r
source("segment-files.R")
segment_laz_files(
  mls_tls = "D:/lidar/forest.laz",
  als = "D:/lidar/airborne.laz",
  output_dir = "D:/lidar/results"
)
```

The script finds the versioned private installation automatically. For a custom
location use `installation_dir` in R or `--install-dir=PATH`. For custom models
use `models_dir` / `--models=PATH`; the directory must contain
`forest_tls_mls/best.pt` and/or `wui_als/best.pt` and their manifests.
Full options: `Rscript segment-files.R --help`.

Use metric coordinates. ALS intensity defaults to **uint16 (0–65535)**, matching
training. If the sensor actually uses uint8, explicitly pass
`--als-intensity=uint8` (or `als_intensity_encoding="uint8"` in R). The script
does not guess the encoding from a tile's maximum or change source Intensity.

Default batches are forest 8 and ALS 2. Reduce them on smaller GPUs with
`--forest-batch=2 --als-batch=1`. `--device=cpu` supports small checks and is slow
for large clouds. The default point guard is 120 million; adjust `--max-points`
or partition large clouds for the receiving computer's RAM.

## Outputs and models

Each family gets its own output subdirectory with a new `*_semantic.laz`,
a class legend/count CSV, a JSON timing/provenance sidecar and resumable work
files. The root has `segmentation-summary.csv`. Existing final outputs are
never overwritten. Processing times include read/write and preprocessing;
model loading is recorded separately.

Both models write **pred_label** and **pred_conf**. Forest output also
contains **hag** and **foliage_prob**. WUI ALS also contains **hag**.
Inventory adds **treeID**; other diagnostics remain in sidecar files. View `pred_label` as a scalar field in CloudCompare; model
class IDs are not LAS/ASPRS Classification codes.

- Forest: original ScanSect 2,000-epoch seed-43 weights, native preprocessing
  and exact heap crop selection. June validation: 99.9738% agreement with
  ScanSect; identical labels, HAG, foliage and confidence to the earlier
  native run. IVF removes isolated points according to the saved contract.
- ALS: DALES eigen13 best validation checkpoint, epoch 547 from the completed
  1,000-epoch run (validation mean IoU 0.7721). Its performance on a new sensor
  or site is not established by that DALES score.

Forest codes: 0 ground, 1 low vegetation, 2 tree trunk, 3 tree branches,
4 tree foliage, 5 coarse woody debris, 6 miscellaneous/other.
ALS codes: 1 ground, 2 vegetation, 3 cars, 4 trucks, 5 power lines,
6 fences, 7 poles, 8 buildings.

## Compatibility and validation

The DLL contains cubins for 75, 80, 86, 89, 90, 100, 103 and 120 plus compute-75
PTX. These are compiled targets, not tests on every GPU. The actual runtime
and driver must also support the target; the installer executes the GPU proof
on the receiving computer. Local hardware validation is Windows 11 / RTX 5080.
Other GPUs and Windows Server versions require validation on those machines.

Release files include `payload/deployment.json`, `artifacts.json`, and
`payload/SHA256SUMS.txt`; the outer ZIP has a separate SHA256 file. The source
tarball can be rebuilt with the matching development tools. See
`docs/transfer.md`, `docs/benchmarking.md` and `docs/windows.md`.

## Rebuild on the development computer

```powershell
.\installer\windows\build-installer.ps1 `
  -ForestCheckpoint "E:/path/scansect-2000-native.pt" `
  -WuiCheckpoint "E:/path/wui_als/best.pt"
```

The builder requires the tested dependencies/runtime and build tools already
installed, records the actual CUDA binary targets, builds source and binary
packages, copies dependencies and model bundles, and creates a versioned ZIP.
It refuses to delete or overwrite an existing release directory.

## Arbor inventory in 0.3.1

`inventory-file.R` is installed beside `segment-files.R`. Source it in a fresh R
session, then call `inventory_laz_file()` on raw TLS/MLS input.
The bundle uses unmodified Arbor 1.1.5 and stock rlas 1.9.5. Their source is
included in `upstream/`. CloudWeaver's R adapters and compatibility risks are
documented in `docs/arbor-compatibility.md`. No dependency patch is installed.
