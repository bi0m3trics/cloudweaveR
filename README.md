# cloudweaveR <img src="inst/img/cloudweaveR-hex.png" align="right" width="130" alt="cloudweaveR logo">

<img src="inst/img/cloudweaveR-banner.png" width="100%" alt="Forest and airborne lidar processing">

cloudweaveR classifies terrestrial, mobile and airborne lidar in R using PointNeXt-S and a C++/CUDA backend. The forest model predicts seven classes, including branches and coarse woody debris. The WUI model predicts eight airborne classes from XYZ. Forest inventory uses Arbor for tree instances and measurements and attaches connected foliage.

The repository is now public: [bi0m3trics/cloudweaveR](https://github.com/bi0m3trics/cloudweaveR).
The package name is `cloudweaveR`; exported functions retain the `cloudweaver_`
prefix. This source prepares **0.3.9**. Download the version actually published
on [Releases](https://github.com/bi0m3trics/cloudweaveR/releases); 0.3.9 assets
will not exist until the maintainer builds and publishes them.

## Install on Windows

Install Windows x64 R 4.6.x, a compatible NVIDIA driver and the Microsoft Visual C++ x64 Redistributable. Extract the published version's small Windows Setup ZIP and run `cloudweaveR-Setup.exe install`. Setup installs cloudweaveR and its R dependencies, the matching Torch runtime, the compiled C++/CUDA backend, and both forest TLS/MLS and WUI ALS checkpoints. It reuses verified compatible components or downloads missing assets, checks their hashes, and tests CUDA operations and both models before creating an activation script that configures all paths. Public downloads need no GitHub account, PAT or GitHub CLI; binary use needs no Python, CUDA toolkit or compilers. Open a fresh R session and source the generated `activate.R` as shown below. The optional offline ZIP includes all assets. See the [Windows guide](docs/install-windows.md) for prerequisites, local assets and mirrors. Installing only the GitHub source package still requires the runtime, backend and weights separately. Version 0.3.9 downloads become available when the maintainer publishes the prepared release.

```r
source(file.path(Sys.getenv("LOCALAPPDATA"), "cloudweaveR", "activate.R"))
source("examples/lo1-common.R") # run from the cloned repository root
inputs <- lo1_inputs()        # verify/extract the shipped ZIP
forest <- file.path(Sys.getenv("CLOUDWEAVER_HOME"), "models", "forest_tls_mls", "best.pt")
segment_lidar(inputs[["C"]], forest, output = "results/LO-1/central-semantic.laz")
inventory <- cloudweaver_inventory_file(inputs[["C"]], forest, "results/LO-1/inventory",
                                      write_cloudcompare = TRUE)
inventory$paths
```

The [LO-1 examples](examples/README.md) ship four LAZ scans in a single ZIP.
Setup installs both checkpoints and the compiled backend and generates their
paths automatically. Its stable activation script selects the last successful
installation; the version-specific script remains available. See the
[fresh-machine steps](docs/install-windows.md#fresh-machine-installation).
There are separate geometry and semantic registration scripts and a central-cloud
segmentation script using `examples/LO-1-C - Cloud.laz`. Paths are relative to the
repo; raw files are extracted only as needed and outputs go under `results/`.
For faster comparisons, both registration examples accept the same XY window.
The ZIP is in Git but excluded from the R package/installer payload; obtain it
from the source checkout. Full semantic runs can take substantial GPU time.

Prediction, inventory, viewing and pairwise registration accept LAS, LAZ, TXT, PTX, PLY and PCD in meters. Install CloudCompare for PTX, point-cloud PLY, PCD and optional BIN export. Set `CLOUDCOMPARE_EXE` if the executable is outside its standard location. TXT accepts XYZ, XYZ intensity, XYZ RGB, or XYZ intensity RGB. Named columns can also supply Classification (0–31). Non-LAS inputs retain fields supported by their converter. Prediction writes LAS/LAZ.

Forest inventory defaults to PTD and writes a single attributed cloud. Use `ground_method="csf"` to select lidR's cloth filter with the training-time parameters, `cache_prepared=TRUE` to save full prepared data, or `write_semantic=TRUE` for a separate semantic cloud. A CloudCompare BIN includes measured DBH bands and labels for accepted trees.

## Current defaults and limits

- **IVF is optional and off by default in 0.3.9.** Set `ivf=TRUE` on forest
  segmentation or raw inventory to restore the previous 1 cm / 27-cell isolated
  return filter. With IVF off, isolated points remain. The separate 4 cm model
  representatives still map probabilities back to source points. The released
  forest weights were trained with IVF; semantic accuracy under the new default
  has not been re-evaluated. See [preprocessing](docs/preprocessing.md).
- Neither released checkpoint uses intensity. Forest uses XYZ/HAG plus
  verticality, linearity and anisotropy; WUI uses XYZ. Changing a scratch-model
  preset does not change a released checkpoint's feature channels.
- Forest exports have `pred_label`, `pred_conf`, `hag`, `foliage_prob`; inventory
  adds `treeID`. Standard fields remain for retained points. Other input extra
  dimensions are omitted from compact exports. WUI has no foliage-specific score.
- Prediction uses bounded crops/buffers, but forest preprocessing holds input
  and prepared LAS data in host memory. `cloudweaver_segment()` defaults to a
  20-million-point preprocessing limit; raw inventory permits 120 million unless
  overridden. These are count limits, not guaranteed memory capacities.
- Geometric registration runs on CPU and loads two scans in memory. Semantic
  registration can use CUDA for classification. Pair outputs merge both inputs,
  replace `PointSourceID`, and do not retain arbitrary extra dimensions. See
  [registration](docs/registration.md), including the separate large-scan tests.

Installation, package/native compilation, training, model loading and prediction
use R/C++/CUDA without Python. The maintainer's current release-archive builder
uses Python helpers. CUDA compatibility depends on the matched R torch/LibTorch,
driver and native backend, not just an installed toolkit. In particular, the
deployment selects CUDA **12.8**, not toolkit **13.3**. Compiled Ampere, Ada and
Blackwell targets require live device checks. See the Windows and release guides.

Loading the package no longer imports torch or starts downloads. Neural classes
are created lazily on first use. The package/project startup selects a supported
CUDA default and disables implicit torch installation in this R session. Install
or reuse the matched runtime explicitly before running a model; see the Windows
guide. A toolkit directory is not a valid `TORCH_HOME`.

## Guides

- [Windows installation and command-line usage](docs/install-windows.md)
- [Train, fine-tune, resume and evaluate](docs/model-training-guide.md)
- [Released architectures and sampling](docs/architecture.md)
- [IVF, terrain, HAG and point coverage](docs/preprocessing.md)
- [Model cards](docs/model-cards.md)
- [Forest inventory and measurement fields](docs/arbor-integration.md)
- [Build from source and run tests](docs/source-install.md)
- [Arbor compatibility and adapters](docs/arbor-compatibility.md)
- [Registration and measured large-scan validation](docs/registration.md)
- [Maintainer release checklist](docs/releasing.md)
- [Validation performed and remaining checks](docs/validation.md)
- [Runnable LO-1 segmentation, two registration pathways and inventory](examples/README.md)
- [Citations](docs/references.md) and [third-party notices](THIRD_PARTY.md)
