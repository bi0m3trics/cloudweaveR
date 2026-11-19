# Deploy cloudweaverR 0.3.1 on another Windows computer

Use the versioned `cloudweaverR-0.3.1-Windows-Setup.zip` release. Its README is
the complete installation and segmentation guide; the build source is
`installer/windows/README.md` in the repository.

The release includes the optimized Windows package, original ScanSect forest
weights migrated to R, the WUI ALS eigen13 checkpoint trained on DALES, all tested R runtime
dependencies, and the Torch/Lantern CUDA DLLs. Nothing is downloaded during
installation. The installer requires 64-bit Windows R 4.6.x, an NVIDIA driver
compatible with the bundled runtime and the Microsoft Visual C++ x64 runtime.
Python, Conda, compilers and a CUDA toolkit are unnecessary on the receiver.

Extract the whole ZIP; run `Cloudweaver-Setup.exe diagnose`, then `install`.
Installation uses `%LOCALAPPDATA%/cloudweaverR/0.3.1` with a private R library,
runtime and models. It verifies every payload file and executes GPU forward,
gradient, point-operation and convolution checks. It loads both model contracts.
The existing user R library and model files from older releases are left intact.

## Prediction entry point

```r
source("segment-files.R")
segment_laz_files(
  mls_tls = "D:/lidar/forest.laz",
  als = "D:/lidar/airborne.laz",
  output_dir = "D:/lidar/results"
)
```

Either input may be omitted. The script also accepts command-line arguments:

```powershell
Rscript.exe segment-files.R --mls="D:/forest.laz" --als="D:/airborne.laz" --output="D:/results"
```

Use meter coordinates and explicitly select `--als-intensity=uint8` only for
an actual uint8 sensor encoding; the default is the trained uint16 encoding.
Intensity ranges are never guessed. The source LAS intensity is preserved.
Use lower batches on small GPUs (`--forest-batch=2 --als-batch=1`). Whole-cloud
preprocessing needs host RAM; `--max-points` is a guard, not memory estimation.

Both outputs include `pred_label`, `pred_conf`, and `hag`; forest also includes
class-4 `foliage_prob`. Inventory adds `treeID`. The exported confidence field is `pred_conf` for both families.
Model labels do not replace LAS Classification. Forest IVF may remove isolated
points. Class legends, counts, per-file JSON provenance/timings and a combined
CSV summary accompany the outputs. Processing times include I/O; model-load
time is separate. Use a fresh output directory for a new completed run.

For a regular package session, first activate this private installation:

```r
source(file.path(Sys.getenv("LOCALAPPDATA"), "cloudweaverR", "0.3.1", "activate.R"))
```

Do this in a fresh R session before loading another torch runtime. The standalone
Windows package ZIP in `payload` can also be installed manually, but it still
requires the exact dependency/runtime stack in `deployment.json`.

## Models and evidence

The forest checkpoint is a weight conversion of the original 2,000-epoch
ScanSect seed-43 model, not the 100-epoch native experiment. Its native saved
epoch is 0 because conversion performed no training; migration metadata records
the original epoch 2000. June agreement is 99.9738%; all optimized native labels,
HAG, foliage probabilities and confidences match the previous native output.
Prediction improved from 1436.31 to 903.50 seconds in the recorded single run.

The ALS checkpoint is the best DALES validation model at epoch 547 of the
completed 1,000-epoch run, with validation mean IoU 0.7721. The 2,000-epoch
scheduler horizon in its training config is not a claim of 2,000 completed epochs.
Neither inter-model agreement nor DALES validation measures accuracy on a new
site. No retraining is required to use either checkpoint on a compatible GPU.

Runtime compatibility is checksum-bound to torch 0.17.0 / LibTorch 2.8.0+cu128.
Cubins target 75, 80, 86, 89, 90, 100, 103 and 120, with compute-75 PTX. Local
execution is verified on Windows 11 / RTX 5080; other hardware must pass its
own installer checks. Source changes to Torch ABI require rebuilding and validation.

The release contains source, binary, manifests, exact dependency versions,
payload checksums and a standalone R script. Build it using
`installer/windows/build-installer.ps1` with explicit forest and DALES checkpoint
paths. Existing release directories are never deleted by the builder.
