# cloudweaveR <img src="docs/branding/cloudweaveR-hex.png" width="150" align="right" alt="cloudweaveR hex logo" />

Python-free PointNeXt-S training, transfer learning, and semantic segmentation
for TLS, MLS, and ALS point clouds from R. For TLS/MLS inventories, CloudWeaver
provides semantics and Arbor provides tree instances and measurements. The main
outputs are an attributed LAS/LAZ and a tree-attribute CSV; QSMs are an internal
measurement step and optional diagnostic output.

cloudweaverR combines R torch/LibTorch with a native C++/CUDA point-cloud
backend. It reads standard LAS/LAZ data, applies a checkpoint-bound
preprocessing recipe, trains or predicts with PointNeXt-S, and writes new
LAS/LAZ files plus CSV metrics and provenance. Python and Conda are not part of
the intended runtime.

<img src="docs/branding/cloudweaveR-banner.png" width="100%" alt="cloudweaveR workflow: semantic segmentation and tree inventory for TLS, MLS, and ALS point clouds" />

## Windows installation

Start with the [Windows installation guide](docs/install-windows.md). This is a
private repository: recipients need repository access to download the
[release assets](https://github.com/bi0m3trics/cloudweaveR/releases).
The source checkout does not contain trained models, the compiled CUDA backend,
or the offline runtime. Use the Windows deployment release for inference;
`remotes::install_github()` alone does not install that deployment.

Maintainers: [commit, push, and publish the prepared Windows assets](docs/github-handoff.md).

### Short version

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

## Status

This repository is the independent successor project being assembled from:

- ScanSect's seven-class TLS/MLS forest modeling and downstream pipeline; and
- the native R PointNeXt-S and DALES ALS work developed in `cloudweaverR`.

The native runtime, DALES workflow, and ScanSect-compatible MLS/TLS processing
path are present. This includes native isolated-voxel filtering, CSF/PTD and
HAG, deterministic eigenfeatures, transactional LAS publication, unified
training/prediction APIs, and an optional learned-semantics-to-Arbor instance
bridge. The forest 100-epoch qualification run is complete and the DALES run
is recorded in the qualification report. Release 0.3.4 uses the original ScanSect seed-43 forest weights and the XYZ-only WUI PointNeXt-S checkpoint. Epoch 99 was selected by validation mIoU from the completed 500-epoch DALES run. Full-resolution evaluation across all 11 official test tiles yielded 62.73% mean IoU and 95.33% overall accuracy.

## Choose a workflow

| Task | R function | Result |
| --- | --- | --- |
| Classify a TLS/MLS or ALS scan | `segment_lidar()` | Semantic LAS/LAZ and an R LAS object |
| Measure individual forest trees | `cloudweaver_inventory_file()` | Attributed LAS/LAZ, tree CSV and audit files |
| Align two TLS/MLS scans | `register_tls_scans()` | Merged cloud in the reference frame and JSON transforms |
| Align using forest ground and boles | `register_tls_scans_semantic()` | Merged cloud and refinement diagnostics |
| Train or fine-tune a checkpoint | `cloudweaver_train()`, `cloudweaver_transfer()` | Training records and checkpoints |
| Inspect labels, confidence or tree IDs | `view_lidar()` | Interactive RStudio Viewer widget |

```r
library(cloudweaverR)
forest <- "models/forest_tls_mls/best.pt"
wui <- "models/wui_als/best.pt"
segment_lidar("airborne.laz", wui)
trees <- cloudweaver_inventory_file("forest.laz", forest, output_dir = "inventory")
read.csv(trees$paths$trees)
view_lidar(trees$paths$las, field = "treeID")
register_tls_scans("reference.laz", "moving.laz")
register_tls_scans_semantic("reference.laz", "moving.laz", forest,
                            output = "moving_semantic_registered.laz")
```

Registration runs on the CPU with the package's C++ spatial index and R LAS/LAZ
I/O. Both scans and the merged result must fit in host memory. With two classified
forest scans, omit the model to reuse their `pred_label` and `hag` fields.
Open `help(package = "cloudweaverR")` for the public function index. Each function has its own help page, including `?segment_lidar`, `?register_tls_scans_semantic` and `?view_lidar`.


## Segment MLS/TLS and ALS files

In PowerShell, after installation:

```powershell
Rscript.exe .\segment-files.R --mls="D:/lidar/forest.laz" --als="D:/lidar/airborne.laz" --output="D:/lidar/results"
```

Either input can be omitted. For RStudio, edit the three paths at the top of
`examples/segment-files.R` and Source it. Results include a new semantic LAZ
for each input, `pred_label`, `pred_conf`, class legends/counts, and timing
records. Forest output also retains `hag` and `foliage_prob`. Original files
are not overwritten. The released WUI PointNeXt-S checkpoint uses centered XYZ coordinates in meters. Each 50-meter core uses a 5-meter buffer and an 8,192-point cap. The model adds pred_label and pred_conf. Source intensity is preserved.

The script defaults to CUDA, forest batch size 16 and ALS batch size 2. For
less VRAM, use `--forest-batch=2 --als-batch=1`. Preprocessing loads the cloud
in host RAM; the point-count guard is configurable with `--max-points` and is
not a memory guarantee. Coordinates must be in meters. Details and class codes
are in [the deployment guide](docs/transfer.md).

## TLS/MLS tree inventory with Arbor

Source `inventory-file.R` from the extracted deployment bundle after installation
(or `examples/inventory-file.R` from this checkout). Call `inventory_laz_file(input,
output_dir, plot_center=c(x,y), plot_radius=11.28, buffer=10, edge_buffer=2)`.
The package entry point is `cloudweaver_inventory_file()`; an already classified
cloud can use `cloudweaver_inventory_las()`.

CloudWeaver supplies semantics and HAG. Stock Arbor supplies passage counts,
woody instances and QSM reconstruction; CloudWeaver extends tree IDs to connected
foliage and uses native Orbicular fitting for DBH. **The exported instance is
wood plus foliage**, not the wood-only reconstruction input.

The LAS extra fields are `pred_label`, `pred_conf`, `hag`, `foliage_prob`, and
`treeID` for inventory. `foliage_prob` is **CloudWeaver's class-4 semantic
probability**, not Arbor's likelihood or tree-assignment confidence. `pred_conf`
is the probability of the winning semantic class. Other diagnostics go into
sidecars. Standard LAS fields remain. WUI ALS has no foliage-specific probability.

Minimum measurable DBH and inventory DBH are 1 cm; minimum measurable radius is
0.5 cm. Native progress remains visible. `cloudweaver_arbor_parameters()` exposes
native settings plus `p$qsm$ransac_tolerance`, a tolerance cap in meters for the
CloudWeaver DBH adapter. It does **not** change native QSM volume fitting.
A valid measured DBH can remain in the tree list with volume marked unavailable.

No modified Arbor or rlas build is required. The Windows deployment uses unmodified
Arbor 1.1.5 and stock rlas 1.9.5, with corresponding source. The maintained
functions and upgrade risks are listed in the [Arbor compatibility guide](docs/arbor-compatibility.md).
See the [inventory guide](docs/arbor-integration.md) for controls, field
definitions, sidecars and limitations.

## See the models on real scans

These figures use predictions from the released **0.3.1** models on the named
files. The forest preview shows HAG, semantic classes, and winning-class confidence.
The WUI preview shows the same three fields in a top-down view.
Class percentages describe point shares, not land-cover area.
Click either figure to enlarge it.

### Forest TLS/MLS: longleaf pine

`IFDP_739890_3462330.laz` is a dense 30 x 30 meter scan. The forest model separates
ground, low vegetation, trunk, branches, foliage, coarse woody debris, and
miscellaneous points. It retained **14,425,913 of 17,381,775 points**
after its saved preprocessing/filtering recipe.

<a href="docs/figures/model-examples/forest-model-diagnostics.png"><img src="docs/figures/model-examples/forest-model-preview.png" width="620" alt="Longleaf pine forest predictions. Left to right: height above ground, predicted classes, prediction confidence." /></a>

*Left to right: height above ground, predicted classes, and prediction confidence.*

This example also exposes uncertainty: **37.22%** of output
points have `pred_conf < 0.60`. That threshold is a review aid, not a rejection
rule or an accuracy estimate. `foliage_prob` is the separate class-4 probability;
it is different from winning-class confidence when another class wins.

### WUI ALS: Coconino, Arizona

The 1 × 1 kilometer USGS tile `w1412n1455` shows the DALES-trained XYZ-only
PointNeXt-S development checkpoint after 100 epochs. Inference used 50-meter
cores, a 5-meter buffer, and up to 8,192 representatives per window. All
**15,558,784 original points** received a prediction.

<a href="docs/figures/model-examples/wui-buffered-results.png"><img src="docs/figures/model-examples/wui-buffered-preview.png" width="620" alt="Coconino tile w1412n1455 showing height above ground, predicted classes, and prediction confidence from left to right." /></a>

*Left: height above ground (0–30+ m). Center: predicted classes. Brown = ground (2), green = vegetation (displayed as
high vegetation, 5), red = buildings (6), and yellow = conductor wires (14).
Blue = cars (64), orange = trucks (65), purple = fences (66), and pink = poles
(67). Codes 64–67 are user-defined. The model predicts one vegetation class
across heights. Right: prediction confidence from blue (0%) to red (100%).*

[ASPRS LAS class definitions](https://asprslas.org/stable/02.00_definition.html).
The height panel uses a 2 m ground surface derived from the original USGS class-2 returns. Height above ground is a visualization field for this XYZ-only model. The colors are figure styling. The display mapping does not change source LAS
classification or CloudWeaver's `pred_label` codes.

Ground, vegetation, and buildings account for **51.12%**, **44.35%**, and **3.92%**
of the predicted points, respectively. Mean confidence was **84.42%**, and
**1.94%** of points had confidence below 0.60. These percentages summarize
the model output. Accuracy on this USGS tile has not been measured against
reference labels.

[Forest example and earlier WUI example provenance](docs/model-examples.md).

## WUI execution improvements (development)

The development source adds cross-tile crop batching, bounded spool/context
caching, CPU preparation during GPU work, and native array/result handling.
Legacy singleton tails are retained to avoid the numerical changes seen when
all crops are combined indiscriminately. Defaults remain conservative; larger
batches require enough GPU memory and can still change predictions near ties.
See [execution controls, compatibility, and validation](docs/wui-performance.md).
The published 0.3.1 Windows deployment predates these changes.

## Model families

```r
library(cloudweaverR)

cloudweaver_model_families()

forest <- cloudweaver_model_spec("forest_tls_mls", epochs = 100)
wui    <- cloudweaver_model_spec("wui_als", epochs = 100)
```

For training new models, the WUI model specification defaults to the 13-channel `eigen13` preset. Intensity is never inferred
from the largest value in a file. The model specification records its source,
encoding, calibration bounds, and out-of-range policy:

```r
wui_u8 <- cloudweaver_model_spec(
  "wui_als",
  intensity = cloudweaver_intensity_contract("uint8")
)

wui_reflectance <- cloudweaver_model_spec(
  "wui_als",
  intensity = cloudweaver_intensity_contract(
    "reflectance", source = "Reflectance", bounds = c(-30, 10),
    out_of_range = "clip"
  )
)
```

Both translate to `IntensityNormalized` on `[0,1]`; the named source field
remains in the working R object for provenance; public exports use the compact field list. The old nine-channel `intensity9` preset is
retained only to reproduce earlier experiments.

| Family | Data type | Classes | Default feature contract |
|---|---|---:|---|
| `forest_tls_mls` | terrestrial/mobile forest scans | 7 | local XYZ, HAG, verticality, linearity, anisotropy |
| `wui_als` | wildland-urban interface ALS; trained on DALES | 8 | local XYZ, HAG, five eigenfeatures, normals, calibrated intensity |

The families share an implementation, not a label space. Checkpoints embed and
enforce their own class, feature, crop, voxel, ground, HAG, and training
contracts.

## Core dependencies

- R and R torch/Lantern with a matching LibTorch runtime;
- `lidR` and `rlas` for LAS/LAZ and catalog integration;
- the package's compiled C++/CUDA backend;
- an NVIDIA driver for GPU training/inference;
- optional `arbor` for its maintained classical MLS/TLS segmentation and QSM
  pipeline.

Receiving computers that install a compatible Windows binary should not need
Python, Conda, Rtools, Visual Studio, CMake, or a CUDA toolkit.

## Project documents

- [Architecture and model boundaries](docs/architecture.md)
- [Migration and implementation plan](docs/migration-plan.md)
- [Arbor integration decisions](docs/arbor-integration.md)
- [Windows/native details](docs/windows.md)
- [DALES workflow](docs/dales.md)
- [Transfer bundle notes](docs/transfer.md)
- [Initial qualification results](docs/qualification-results.md)

## Upstream integrations

cloudweaverR uses maintained public APIs from
[lidR](https://github.com/r-lidar/lidR) and optionally
[Arbor](https://github.com/r-lidar/arbor). Those projects remain independent
dependencies with their own GPL licenses and attribution. Their source is not
vendored into this repository.

Runtime and accuracy comparisons use the separated protocol in
[`docs/benchmarking.md`](docs/benchmarking.md); preprocessing, model-only
inference, fixed-crop evaluation, and full-file prediction are not collapsed
into a single timing number.

## References

- [PointNeXt-S architecture and official source configuration](https://arxiv.org/abs/2206.04670)
- [PointNeXt](https://doi.org/10.52202/068431-1685)
- [SegmentedForests](https://doi.org/10.1093/forestry/cpaf062)
- [ForestSemantic](https://doi.org/10.1080/10095020.2024.2313325)

Pinned source revisions, implementation provenance, and licensing notes are in
[`docs/references.md`](docs/references.md).


## Source, development and release handoff

See [source installation](docs/source-install.md), [contributing](CONTRIBUTING.md),
[model contracts](docs/model-cards.md), [release notes](NEWS.md) and the
[GitHub handoff guide](docs/github-handoff.md). Source CI does not certify CUDA.
Third-party licenses are described in [THIRD_PARTY.md](THIRD_PARTY.md).
