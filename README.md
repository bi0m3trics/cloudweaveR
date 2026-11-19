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

1. Install 64-bit Windows R 4.6.x, an NVIDIA driver compatible with the bundled
   runtime, and the Microsoft Visual C++ x64 runtime.
2. If downloading the numbered GitHub release parts, run the supplied
   `Join-Release.ps1` first. Extract `cloudweaverR-0.3.1-Windows-Setup.zip`; keep `payload` beside
   `Cloudweaver-Setup.exe`.
3. Run `Cloudweaver-Setup.exe diagnose`, then
   `Cloudweaver-Setup.exe install` from PowerShell or Command Prompt.
4. Run `segment-files.R` with your MLS/TLS and/or ALS LAZ paths, as shown below.

The installer uses a versioned private library under
`%LOCALAPPDATA%/cloudweaverR/0.3.1` and normally does not need elevation.
The offline bundle contains the tested R dependencies, R torch 0.17.0 /
LibTorch 2.8.0+cu128 runtime, binary package, and both models. Installation runs
a real CUDA forward/gradient proof. Python, Conda, Rtools, Visual Studio, CMake,
NVCC, and a CUDA toolkit are not required on the receiving computer. See
[`installer/windows/README.md`](installer/windows/README.md) for build and
repair details.

## Status

This repository is the independent successor project being assembled from:

- ScanSect's seven-class TLS/MLS forest modeling and downstream pipeline; and
- the native R PointNeXt-S and DALES ALS work developed in `cloudweaverR`.

The native runtime, DALES workflow, and ScanSect-compatible MLS/TLS processing
path are present. This includes native isolated-voxel filtering, CSF/PTD and
HAG, deterministic eigenfeatures, transactional LAS publication, unified
training/prediction APIs, and an optional learned-semantics-to-Arbor instance
bridge. The forest 100-epoch qualification run is complete and the DALES run
is recorded in the qualification report. Release 0.3.1 ships the original
ScanSect 2,000-epoch seed-43 weights migrated to the native forest runtime,
and DALES's best validation checkpoint (epoch 547 from the completed
1,000-epoch run). It does not ship the weaker 100-epoch forest experiment as
the default forest model. Validation on another sensor/site remains necessary.

## Segment MLS/TLS and ALS files

In PowerShell, after installation:

```powershell
Rscript.exe .\segment-files.R --mls="D:/lidar/forest.laz" --als="D:/lidar/airborne.laz" --output="D:/lidar/results"
```

Either input can be omitted. For RStudio, edit the three paths at the top of
`examples/segment-files.R` and Source it. Results include a new semantic LAZ
for each input, `pred_label`, `pred_conf`, class legends/counts, and timing
records. Forest output also retains `hag` and `foliage_prob`. Original files
are not overwritten. ALS intensity defaults to declared uint16; use
`--als-intensity=uint8` only when that is the sensor's actual encoding.

The script defaults to CUDA, forest batch size 8 and ALS batch size 2. For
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

No modified Arbor or rlas build is required. The offline bundle uses unmodified
Arbor 1.1.5 and stock rlas 1.9.5, with corresponding source. The maintained
functions and upgrade risks are listed in the [Arbor compatibility guide](docs/arbor-compatibility.md).
See the [inventory guide](docs/arbor-integration.md) for controls, field
definitions, sidecars and limitations.

## See the models on real scans

These figures use predictions from the released **0.3.1** models on the named
files. They show HAG, semantic classes, and winning-class confidence. Displays
use a reproducible sample of 350,000 points; class counts use every output point.
Class percentages describe point shares, not land-cover area.
Click either figure to enlarge it.

### Forest TLS/MLS: longleaf pine

`IFDP_739890_3462330.laz` is a dense 30 x 30 meter scan. The forest model separates
ground, low vegetation, trunk, branches, foliage, coarse woody debris, and
miscellaneous points. It retained **14,425,913 of 17,381,775 points**
after its saved preprocessing/filtering recipe.

[![Forest model: HAG, seven semantic classes, confidence, and full-cloud class counts](docs/figures/model-examples/forest-model-diagnostics.png)](docs/figures/model-examples/forest-model-diagnostics.png)

This example also exposes uncertainty: **37.22%** of output
points have `pred_conf < 0.60`. That threshold is a review aid, not a rejection
rule or an accuracy estimate. `foliage_prob` is the separate class-4 probability;
it is different from winning-class confidence when another class wins.

### WUI ALS: Coconino, Arizona

`USGS_LPC_AZ_Coconino_2019_B19_w1414n1474.laz` is a 1 x 1 kilometer airborne tile.
The **DALES-trained WUI model** predicts ground, vegetation, cars, trucks, power
lines, fences, poles, and buildings. Unlike the forest model, it does not split
vegetation into trunk, branches, and foliage. This run used all **26,146,412 points**
and explicitly declared uint16 intensity encoding.

[![WUI model: HAG, eight semantic classes, confidence, and full-tile class counts](docs/figures/model-examples/wui-model-diagnostics.png)](docs/figures/model-examples/wui-model-diagnostics.png)

The USGS source includes **3,651,275 withheld-flagged points**, retained in this
demonstration. Mean confidence is **0.500**, with
**96.56%** below 0.60. These are model scores, not validation
against reference labels. The very high low-confidence fraction makes this
a transfer example that needs careful review. High confidence can still accompany errors on a new
site or sensor. Class codes belong to their model family: forest class 2 means
trunk; WUI class 2 means vegetation. Neither legend is the ASPRS Classification
dictionary.

[Example provenance, limitations, timings, and reproduction](docs/model-examples.md).

## Model families

```r
library(cloudweaverR)

cloudweaver_model_families()

forest <- cloudweaver_model_spec("forest_tls_mls", epochs = 100)
wui    <- cloudweaver_model_spec("wui_als", epochs = 100)
```

The WUI ALS model defaults to the 13-channel `eigen13` preset. Intensity is never inferred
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

## Intended workflows

```r
# Model creation (untrained)
spec <- cloudweaver_model_spec("forest_tls_mls", epochs = 100)
model <- cloudweaver_build_model(spec, device = "cuda")

# Existing native checkpoint workflow
model <- cloudweaver_load_model("models/forest/best.pt", device = "cuda")
result <- cloudweaver_predict_file(
  "plot.laz",
  model,
  output = "plot_classified.laz",
  work_dir = "plot-work"
)
```

The completed unified API will also accept vectors of files and
`lidR::LAScatalog` objects, produce combined CSV summaries, support resumable
training and transfer learning, and optionally apply Arbor's MLS/TLS instance
and QSM workflow after learned semantics.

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
