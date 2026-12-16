# LO-1 examples

Run these scripts from the **repository root**, after activating the installed
cloudweaveR 0.3.9 package and matching runtime. Source installation, model weights
and the CUDA point-operation backend are separate prerequisites. This source
prepares 0.3.9; its binary release must be built/published before normal setup.

On a fresh machine, use the Windows installer to obtain the runtime, compiled
backend and both checkpoints along with the package. In a fresh R session call
`source(file.path(Sys.getenv("LOCALAPPDATA"),"cloudweaveR","activate.R"))`
before these examples. Setup-generated activation supplies
`CLOUDWEAVER_FOREST_MODEL` and the runtime/backend paths automatically. No
`E:/lidar_temp/...` path or manually downloaded checkpoint is needed. Use the
printed activation path for a custom installation root.

When reusing a runtime outside your active R libraries/release caches, restart R
and set `Sys.setenv(CUDA="12.8", TORCH_INSTALL="0",
TORCH_HOME="C:/path/to/existing/runtime")` before loading packages or examples.
Keep working from the repository root; `TORCH_HOME` identifies the separate
LibTorch/Lantern root, not the checkout. See the
[runtime troubleshooting guide](../docs/install-windows.md#torch-runtime-and-cuda-133-errors).

Package loading and the geometry pathway no longer eagerly load torch/LibTorch
or start runtime downloads. Neural examples still need the matched runtime.
If an older installed build asks to install CUDA 13.3 on `library()`, restart R,
set `CUDA="12.8", TORCH_INSTALL="0"` before rebuilding/loading, and install the
corrected source. Source the new helper before loading dependencies during
development; an already loaded old namespace must be replaced by a fresh session.

Fresh command-line sessions can use the existing activation script under
`CLOUDWEAVER_HOME` or the default versioned local installation. A loaded older
namespace is rejected; restart R rather than replacing it in place. These
examples are pinned to the package's internal compact-column-safe LAS writer;
recheck that helper when upgrading the package/rlas combination.

The tracked [LO-1-scans.zip](LO-1-scans.zip) contains four real LAZ scans. Helpers
verify archive and extracted-file SHA-256 values in
[LO-1-manifest.csv](LO-1-manifest.csv), extract only missing files beside the ZIP,
and refuse to overwrite a changed existing file. Inputs and outputs use relative
paths. Individual LAZ files and generated results are Git-ignored. The ZIP is
about 75 MiB, below GitHub's per-file 100 MiB push limit, and is included once in the
repository. It is deliberately excluded from the R source/binary package to keep
package installation small; clone/download the repo to obtain the example data.
Push it with Git; the browser upload limit is lower. Git can warn about files
above 50 MiB while accepting them. See [GitHub's file-size documentation](https://docs.github.com/en/repositories/working-with-files/managing-large-files/about-large-files-on-github).

| File | Points | Role |
|---|---:|---|
| `LO-1-C - Cloud.laz` | 4,592,128 | Fixed central reference and segmentation input |
| `LO-1-1 - Cloud.laz` | 4,859,953 | Moving station 1 |
| `LO-1-2 - Cloud.laz` | 4,215,099 | Moving station 2 |
| `LO-1-3 - Cloud.laz` | 4,515,313 | Moving station 3 |

All four sum to **18,182,493 observations**. Registration retains overlapping
observations; it does not deduplicate the scans. These examples load scans and
the final merged cloud in host memory and need several GB of available RAM.
They are not the separate disk-backed 235/290-million-point audit workflow.
The scans are examples, not labeled semantic accuracy or survey-control fixtures.

The supplied files contain zero `ReturnNumber`/`NumberOfReturns` values. lidR
reports these invalid LAS return metadata as warnings; examples retain the
provided values rather than invent pulse information. Merging different LAS
offsets can also warn about quantization onto the reference grid. Validation
checks point counts, coordinate precision and retained attributes separately.

Full semantic inference can produce many thousands of crops per scan and take
substantial GPU time. For a quicker comparison, use the **same XY window** for
both pathways:

Semantic examples require the forest checkpoint separately from the source
package. Activate a release containing it, or configure your existing checkpoint
before running the code below:

```r
Sys.setenv(CLOUDWEAVER_FOREST_MODEL="C:/path/to/forest_tls_mls/best.pt")
```

Replace that path with a real native forest checkpoint. This setting affects
only the current R session and does not download weights. Alternatively, pass
`model="C:/path/to/forest_tls_mls/best.pt"` directly to each semantic example.
The resolver checks the explicit environment setting first, then
`CLOUDWEAVER_HOME/models/forest_tls_mls/best.pt`, then
`models/forest_tls_mls/best.pt` under the specified `root`. An invalid explicit
setting raises an error rather than silently selecting other weights.

```r
source("examples/lo1-common.R")
bounds <- lo1_reference_bounds(width=40) # meters; centered on sampled C medians
source("examples/register-lo1-geometry.R")
quick_geometry <- run_lo1_geometry(bounds=bounds, output_dir="results/LO-1/geometry-window")
source("examples/register-lo1-semantic.R")
quick_semantic <- run_lo1_semantic(bounds=bounds, output_dir="results/LO-1/semantic-window")
```

The center is data-derived, not a surveyed field center. `bounds` is
`c(xmin,ymin,xmax,ymax)` and can instead be user-specified in the scan coordinates.
The identical window is applied to all four scans; counts then refer only to
that window. `bounds=NULL` (default) processes full files. Segmentation also
accepts `bounds` for a central-cloud-only preview. The original archive/scans are
never rewritten; cropped inputs and their counts are recorded under each output.

## Segment the central cloud

```r
source("examples/segment-lo1.R")
result <- run_lo1_segmentation()
result$output
```

The input is `examples/LO-1-C - Cloud.laz`, extracted from the archive. The output
is `results/LO-1/segmentation/LO-1-C_segmented.laz`, with `pred_label`,
`pred_conf`, `hag`, `foliage_prob`. Standard fields remain; other extra dimensions
are omitted by the compact semantic export. IVF is **off by default**. Use
`run_lo1_segmentation(ivf=TRUE, output_dir="results/LO-1/filtered")` to compare
the old filter. Use a fresh output/work directory for each configuration.

`lo1_forest_model()` locates the forest checkpoint as described above.
You can instead pass a checkpoint path or loaded model via
`model=...`, and explicitly choose `device="cpu"` when a CPU backend is installed.
Model setup is checked before extracting/cropping scans or creating output
directories. An earlier failed run may already have created crops; keep those
files and choose a new output directory when retrying.

## Geometry-only registration

```r
source("examples/register-lo1-geometry.R")
geometry <- run_lo1_geometry()
geometry$pairs
geometry$merged
```

This uses all four original scans. C stays fixed; stations 1, 2 and 3 are fitted
independently to C through `register_tls_scans()`, with 0.20 m initial voxels,
2 m maximum distance and a 10% held-out-overlap threshold. No semantic model or
GPU is needed. A failed pair stops the example; no rejected transform is forced.

## Semantic registration

```r
source("examples/register-lo1-semantic.R")
semantic <- run_lo1_semantic()
semantic$pairs
semantic$merged
```

This classifies each of the four scans **once** with the forest model and
retains semantic files, then calls `register_tls_scans_semantic(model=NULL)` on
their shared `pred_label`/HAG fields. CUDA accelerates classification when
available; geometric fitting remains CPU work. The semantic pair API uses its
fixed 0.10 m voxel / 0.75 m distance / 5% overlap settings, so this comparison is
between the two actual supported pathways, not a controlled single-variable
ablation. The geometry example uses stricter explicit settings.

The new IVF default can change both predicted semantics and the input to the
semantic registration. Retention/fixture checks do not establish accuracy on
these scans. With IVF on, the merged semantic count can be smaller.

## Interpret registration outputs

Each registration example writes three `station-N-to-C.laz` **pair** outputs,
their JSON reports, `pair-quality.csv`, `transforms.rds`, and a final
`LO-1_registered.laz` in its own results directory. Package pair files already
contain C plus the moving scan and replace `PointSourceID` with 1/2. Do not
concatenate those pair files: that would include C three times.

The helper instead applies the reported rigid poses to the original (geometry)
or separately classified (semantic) scans and assembles each scan exactly once.
The added `registration_scan` field means 0=C, 1=station 1, 2=station 2,
3=station 3. Original standard `PointSourceID` values in those inputs are retained
in this final assembly. Shared LAS extra dimensions can travel through lidR,
but this is not a bitwise-preservation guarantee: transformed coordinates are
quantized to the LAS grid and semantic input has already used compact exports.
Check pair overlap/residuals and inspect geometry; no external control is provided.

```r
registered <- lidR::readLAS(geometry$merged$output)
view_lidar(registered, field="registration_scan")
```

Each output directory must be new/empty. Original scans are never overwritten.
For a different output location pass `output_dir=...`; paths in the examples do
not depend on the maintainer's drive letters.

## Optional inventory and reusable scripts

`inventory-lo1.R` demonstrates the separate semantic-to-instance/measurement
workflow on the same central cloud. It needs pinned Arbor and can take longer
because it reconstructs QSMs. Semantic classes alone are not tree instances.

```r
source("examples/inventory-lo1.R")
paths <- run_lo1_inventory()
```

`segment-files.R` and `inventory-file.R` remain general-purpose release helpers.
The obsolete `standard-las.R` and `standard-tls-quick.R` examples were retired;
the latter used an old package name and unrelated viewers.

All four main demonstrations can also be run with `Rscript examples/NAME.R`.
See [preprocessing](../docs/preprocessing.md), [registration](../docs/registration.md)
and [validation status](../docs/validation.md) for limits and evidence.
