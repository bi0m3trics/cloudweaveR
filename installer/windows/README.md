# Windows installation and command-line usage

Download a published version from https://github.com/bi0m3trics/cloudweaveR/releases.
The source is public at https://github.com/bi0m3trics/cloudweaveR. Normal public
downloads need no account, PAT or GitHub CLI. This source prepares 0.3.9; its
assets are unavailable until built/published. Use the version actually installed.

Use Windows x64, 64-bit R 4.6.x, a compatible NVIDIA driver and the Microsoft Visual C++ x64 runtime. Install CloudCompare for PTX, PLY, PCD or measurement BINs. Extract the small `cloudweaveR-0.3.9-Windows-Setup.zip` to a writable directory. Setup checks the existing R torch runtime in `TORCH_HOME`, installed R libraries and cloudweaveR caches. It reuses a runtime in place after a matching LibTorch build and live CUDA tests pass. Keep that runtime at its original path. If needed, setup obtains missing runtime components and verifies their SHA-256 checksums.

Setup looks for each missing archive in a sibling `assets` folder, then in the local directory or HTTPS mirror specified by `CLOUDWEAVER_ASSET_SOURCE`. With no override it uses the tagged GitHub release. For example, set `$env:CLOUDWEAVER_ASSET_SOURCE = "D:/cloudweaveR/assets"` in PowerShell before setup. An explicit source must contain every missing archive. For disconnected installation, extract the optional offline ZIP with its complete assets folder.

Default native targets are 7.5, 8.0, 8.6, 8.9, 9.0, 10.0, 10.3 and 12.0, plus
7.5 PTX. Confirm the release manifest. Compiled targets alone do not establish
hardware support: setup must pass live point operations and convolution backward
with the selected GPU, matching LibTorch and compatible NVIDIA driver.

 In PowerShell, change to the extracted directory and run:

```powershell
.\cloudweaveR-Setup.exe install
```

Setup installs the package/dependencies, matched Torch runtime, native backend
and both released checkpoints without user-supplied model paths. It verifies
files, CUDA/autograd/convolution and a forward pass for both models, records
`installation.json`, and prints its activation path. It creates a stable
`%LOCALAPPDATA%/cloudweaveR/activate.R` entry point only after those checks pass.
Activation configures all runtime, backend and checkpoint paths automatically.
No development-machine paths, Python or compilers are needed. R 4.6.x, the NVIDIA
driver and Microsoft VC++ x64 runtime remain prerequisites, checked before
component installation. Setup does not silently modify those system components.

Optional flags are `--install-root "D:/cloudweaveR"`,
`--asset-source "D:/release/assets"` (or an HTTPS mirror), `--rscript PATH` and
`--log PATH`. Use the printed activation path for a custom destination.

The
general `segment-files.R` helper is beside Setup. For the supplied LO-1 data,
obtain the source repository, activate the installed package, then run
`source("examples/lo1-common.R"); lo1_inputs()` in R from that checkout root.
The following commands are relative to the repo, not the extracted Setup folder:

```powershell
Rscript.exe .\examples\segment-files.R --mls="examples/LO-1-C - Cloud.laz" --output="results/LO-1/forest"
Rscript.exe .\examples\segment-files.R --als="D:/lidar/airborne.las" --output="D:/results/airborne"
```

In a fresh R session:

```r
source(file.path(Sys.getenv("LOCALAPPDATA"),"cloudweaveR","activate.R"))
root <- Sys.getenv("CLOUDWEAVER_HOME")
source("examples/lo1-common.R")
inputs <- lo1_inputs()
fit <- cloudweaver_inventory_file(inputs[["C"]],file.path(root,"models","forest_tls_mls","best.pt"),
                                  "results/LO-1/inventory",write_cloudcompare=TRUE)
print(fit$paths)
```

For a custom installation set `CLOUDWEAVER_INSTALL_ROOT` before setup and use the activation path printed by the installer. The training and architecture guides accompany the setup and are installed under the package's guides directory (`system.file("guides",package="cloudweaveR")`).

The matched runtime is R torch 0.17.0 / LibTorch 2.8.0+cu128. An installed CUDA
toolkit 13.3 is not a supported 13.3 R torch runtime. If that version is selected
by a manual install, restart R and set `Sys.setenv(CUDA="12.8")` before importing
torch; use Setup to reuse/install the matched runtime. Do not point `TORCH_HOME`
at the toolkit or replace compatible runtime files. Binary users need no Python
or compiler toolchain. The maintainer's archive packer has separate prerequisites.

The corrected package loads torch lazily and does not download software during
`library(cloudweaveR)`. Runtime setup is explicit; new activation scripts select
CUDA 12.8 and disable implicit installation before loading the package. Source
users must rebuild/install the corrected source and restart R; already installed
older 0.3.9 code retains the eager import. The repo's `.Rprofile` also protects
RStudio/pkgload startup. Reuse a matching LibTorch/Lantern `TORCH_HOME`, not a
toolkit directory. See the detailed Windows guide for the manual install sequence.

In 0.3.9 forest IVF is optional and **off by default**, preserving isolated
returns. Use `ivf=TRUE` in R or `--ivf=TRUE` in `segment-files.R` for the prior
filter. The script applies that flag only to forest input. Model representatives
remain 0.04 m. New default-off semantic accuracy has not been re-evaluated; weights
are unchanged. Use a new work directory. See the included `guides/` directory for
preprocessing, registration, Arbor references and maintainer release instructions.
