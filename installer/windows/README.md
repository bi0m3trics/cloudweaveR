# Windows component installer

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

## Building a release

Use `build-installer.ps1 -PreparedPayload <tested-payload>` to package an existing
validated runtime, dependency set and model pair, or pass -ForestCheckpoint
and -WuiCheckpoint in a configured maintainer build environment. Building uses
Python 3.11+ standard library, Windows R build tools and the .NET Framework
compiler. End users need only R and the runtime prerequisites above.
Use a new release version for changed code or model weights. Publish the setup
ZIP and all files under assets/ to the release tag in release.dcf.
