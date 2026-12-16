# Windows installation and command-line usage

The public source is https://github.com/bi0m3trics/cloudweaveR and public assets
are at https://github.com/bi0m3trics/cloudweaveR/releases. A GitHub account, PAT
and GitHub CLI are not required for normal public downloads. This source
prepares 0.3.9; use the version actually published/installed until its assets
are built and uploaded. Source ZIPs do not include models or the GPU deployment.

Use Windows x64, 64-bit R 4.6.x, a compatible NVIDIA driver and the Microsoft Visual C++ x64 runtime. Install CloudCompare for PTX, PLY, PCD or measurement BINs. Extract the small `cloudweaveR-0.3.9-Windows-Setup.zip` to a writable directory. Setup checks the existing R torch runtime in `TORCH_HOME`, installed R libraries and cloudweaveR caches. It reuses a runtime in place after a matching LibTorch build and live CUDA tests pass. Keep that runtime at its original path. If needed, setup obtains missing runtime components and verifies their SHA-256 checksums.

Setup looks for each missing archive in a sibling `assets` folder, then in the local directory or HTTPS mirror specified by `CLOUDWEAVER_ASSET_SOURCE`. With no override it uses the tagged GitHub release. For example, set `$env:CLOUDWEAVER_ASSET_SOURCE = "D:/cloudweaveR/assets"` in PowerShell before setup. An explicit source must contain every missing archive. For disconnected installation, extract the optional offline ZIP with its complete assets folder.

The default native build targets Turing 7.5, Ampere 8.0/8.6, Ada 8.9, Hopper 9.0,
and Blackwell 10.0/10.3/12.0, plus 7.5 PTX for driver JIT. Confirm the actual
release manifest. Compiled targets do not prove LibTorch/driver compatibility
or testing on every architecture. Setup must pass live point operations and
convolution backpropagation on the selected device.

 In PowerShell, change to the extracted directory and run:

```powershell
.\cloudweaveR-Setup.exe install
```

Setup verifies files and tests GPU operations; its final message identifies the
activation script. For LO-1, obtain the source checkout and extract its data with
`source("examples/lo1-common.R"); lo1_inputs()` after activation. The example
archive is not included in the small Setup ZIP. Run these from the repo root:

```powershell
Rscript.exe .\examples\segment-files.R --mls="examples/LO-1-C - Cloud.laz" --output="results/LO-1/forest"
Rscript.exe .\examples\segment-files.R --als="D:/lidar/airborne.las" --output="D:/results/airborne"
```

In a fresh R session:

```r
source(file.path(Sys.getenv("LOCALAPPDATA"),"cloudweaveR","0.3.9","activate.R"))
root <- Sys.getenv("CLOUDWEAVER_HOME")
source("examples/lo1-common.R") # run from the cloned repo root
inputs <- lo1_inputs()
fit <- cloudweaver_inventory_file(inputs[["C"]],file.path(root,"models","forest_tls_mls","best.pt"),
                                  "results/LO-1/inventory",write_cloudcompare=TRUE)
print(fit$paths)
```

For a custom installation set `CLOUDWEAVER_INSTALL_ROOT` before setup and use the activation path printed by the installer. The training and architecture guides accompany the setup and are installed under the package's guides directory (`system.file("guides",package="cloudweaveR")`).

## Fresh-machine installation

Install Windows x64 R **4.6.x**, a compatible NVIDIA driver, and the official
Microsoft Visual C++ x64 Redistributable first. Setup detects missing prerequisites
and stops with instructions; it does not silently install system software.
Python, a CUDA toolkit and compiler toolchains are not needed for binary use.

Extract the published **0.3.9 Windows Setup ZIP**, then run:

```powershell
.\cloudweaveR-Setup.exe install
```

Setup installs the package and R dependencies, a matching Torch runtime, the
packaged C++/CUDA backend, and **both forest TLS/MLS and WUI ALS checkpoints**.
Missing components come from the matching release; verified existing components
can be reused. Each archive and extracted file is checked against its index.
Setup tests native CUDA/autograd/convolution and a forward pass for both models
before writing the ready activation entry point. It records the selected paths,
hashes and GPU checks in the versioned `installation.json`/`installation.rds`.

In a fresh R session:

```r
source(file.path(Sys.getenv("LOCALAPPDATA"), "cloudweaveR", "activate.R"))
forest_checkpoint <- Sys.getenv("CLOUDWEAVER_FOREST_MODEL")
wui_checkpoint <- Sys.getenv("CLOUDWEAVER_WUI_MODEL")
```

Activation selects the installed R libraries, CUDA 12.8 runtime, backend DLL and
both model paths. No path from the maintainer's computer is needed. The stable
entry point selects the last successfully configured version; a version-specific
`activate.R` is also retained, with `quickstart.R` beside it. Source activation
before loading torch/cloudweaveR. A conflicting loaded package/runtime is rejected
and requires a restart. Do not move installed folders; use Setup to install anew.

To run the repository's semantic example, obtain the checkout and its LO-1 ZIP,
then, after activation:

```r
setwd("C:/path/to/cloudweaveR")
source("examples/register-lo1-semantic.R")
bounds <- lo1_reference_bounds(width=40)
result <- run_lo1_semantic(bounds=bounds)
```

For a nondefault destination or local assets use
`--install-root "D:/cloudweaveR" --asset-source "D:/release/assets"` on the
Setup command. Source the activation path printed by Setup. The offline ZIP
contains all assets; the small Setup ZIP requires network access or local assets
for any missing components. Retry/repair with `cloudweaveR-Setup.exe repair`.
Before publication, use the complete local `windows` build folder to test;
unpublished GitHub URLs cannot supply 0.3.9 assets.

## Torch runtime and CUDA 13.3 errors

The corrected source loads torch lazily: `library(cloudweaveR)` does not start a
torch download or require LibTorch to be installed. Startup selects CUDA 12.8
when the selector is absent/unsupported, preserves explicit CPU selection, and
sets `TORCH_INSTALL=0` for this R session. A matching runtime found in configured
R libraries/versioned caches can be selected by its build metadata; real load
and device checks remain necessary. Explicit `TORCH_HOME` is not overwritten.
The project `.Rprofile` configures the environment before RStudio/pkgload can
load dependencies. Restart R after installing the corrected source.

The matched deployment uses **R torch 0.17.0 / LibTorch 2.8.0+cu128**. The runtime
selector is `CUDA="12.8"`. The CUDA toolkit installed for other software, or
the maximum CUDA version printed by the driver, does not choose R torch's binary.
If you receive `Unsupported CUDA version "13.3"`, close the R session and let
Setup install/reuse the matched runtime. For a deliberate manual runtime install,
start a fresh R session and select before importing torch:

```r
Sys.setenv(CUDA="12.8")
Sys.setenv(TORCH_INSTALL="0") # disable implicit downloads during namespace loading
torch::install_torch() # only if the matching runtime is missing
```

Then restart R and activate the installed cloudweaveR release. Do not reinstall
a working matching runtime or point `TORCH_HOME` at an NVIDIA toolkit directory;
it identifies the LibTorch/Lantern runtime root. An existing runtime can be reused
only after version/build and live tests pass. Keep reused files in place.

The checkout, R package library, Torch runtime and checkpoint are separate paths.
Working from `E:/cloudweaveR` does not make an external runtime discoverable.
For a source installation with an existing matched runtime elsewhere, restart R
and configure it **before** `library(torch)`, `library(cloudweaveR)` or sourcing
examples:

```r
Sys.setenv(CUDA="12.8", TORCH_INSTALL="0",
           TORCH_HOME="C:/path/to/existing/runtime")
library(cloudweaveR)
stopifnot(torch::torch_is_installed(), torch::cuda_is_available())
```

Use the actual runtime root containing `build-version` and `lib/torch.dll` plus
`lib/lantern.dll`. Changing the environment after torch has loaded is not a
reliable repair; restart first. Runtime errors include the selected paths to
help distinguish a missing installation from the wrong selection. Do not copy
the runtime into the repository or download another one just to change paths.

CPU use is explicit (`device="cpu"`) and still needs a compatible torch and
point-operation backend. No Python, Conda, Rtools, MSVC or toolkit is required by
ordinary binary users. Maintainer archive building has separate prerequisites.

For source users, rebuild/install `E:/cloudweaveR` (or your local checkout) after
this fix, then restart R. An already installed older 0.3.9 build still has the
eager import. Verify your selected copy with `find.package("cloudweaveR")` and
`packageVersion("cloudweaveR")`; the version alone does not identify an unreleased
source fix. `cloudweaver_install_runtime()` is now callable before torch loads;
release-asset installation still requires the matching published tag or local
asset source. Manual `torch::install_torch()` above uses official R torch assets.

## Forest IVF behavior in 0.3.9

Forest segmentation and raw inventory now default to `ivf=FALSE`; isolated input
returns are retained. Set `ivf=TRUE` to restore the prior filter. This differs
from the 0.04 m model representative sampling, which remains in use. The old
weights were trained with IVF, and default-off semantic accuracy has not been
re-evaluated. Use new work directories for this release and when toggling IVF.

```powershell
Rscript.exe .\examples\segment-files.R --mls="examples/LO-1-C - Cloud.laz" --output="results/LO-1/filtered" --ivf=TRUE
```

The R entry points accept the same named option. WUI does not apply forest IVF;
the combined example script forwards the flag only to the forest job. See the
included preprocessing, architecture, registration and release guides for point
coverage, compact output fields, host-memory limits and validation status.
