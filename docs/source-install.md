# Source installation

The public repository is https://github.com/bi0m3trics/cloudweaveR. No PAT or
GitHub account is needed to clone it:

```sh
git clone https://github.com/bi0m3trics/cloudweaveR.git
cd cloudweaveR
```

Ordinary Windows users can use the small Windows installer or optional offline ZIP without compilers. Source
installation needs R and its compiler toolchain; trained weights, Torch runtime
and the CUDA backend are separate from the Git repository.

The source package no longer eagerly imports torch or constructs neural module
classes at namespace load. Package installation and geometry helpers can load
without LibTorch; neural execution still requires the matched runtime. Project
startup selects a supported runtime and disables implicit torch downloads before
RStudio/pkgload loads dependencies. Explicitly install/reuse the runtime, then
restart R. Existing installed copies must be rebuilt to receive this fix.

On Windows, the R package DLL uses Rtools (GNU C++17/Rcpp). The separate native
torch DLL uses MSVC, CMake and NVCC for CUDA; it must match R torch/Lantern and
LibTorch. Its narrow C binding follows the R torch extension example, rather
than loading a Python PyTorch extension. Do not pass C++ standard-library objects
between Rtools and MSVC components. Runtime DLL discovery and ownership follow
the package's Lantern adapter and matching runtime manifest.

```r
Sys.setenv(CUDA="cpu") # set before installing/loading torch; GPU deployment uses 12.8
install.packages(c("torch","Rcpp","RcppEigen","digest","jsonlite","lidR",
  "rlas","RCSF","geometry","data.table","terra","sf","ps","processx","testthat"))
torch::install_torch()
source("tools/install-arbor.R")
install_arbor_github() # pinned, unmodified upstream Arbor
```

```sh
R CMD INSTALL .
Rscript tools/test-source.R
```

Arbor 1.1.5 at commit `a2b487f4a23236a42eec50cb6583a5eae15593ed` and stock rlas
1.9.5 are the tested versions. No dependency patch is needed. The maintained R
adapter boundaries and upgrade checklist are in `docs/arbor-compatibility.md`.

For a Windows CUDA source build, install the compatible LibTorch development headers, MSVC, CMake and NVCC, then run
`tools/build-windows.R`, then `tools/stage-native.R`. Reinstall and load the forest checkpoint with
`cloudweaveR::cloudweaver_load_model("models/forest_tls_mls/best.pt", device = "cuda")` in a fresh R session. Compiled GPU targets
are not a substitute for hardware validation. Linux/macOS full prediction is
not certified by the Windows tests.

The matched GPU runtime is R torch 0.17.0 / LibTorch 2.8.0+cu128. Set
`CUDA="12.8"` before loading torch for a GPU installation. An installed toolkit
13.3 is not a selectable 13.3 R torch runtime. Use `CUDA="cpu"` above for CPU
helper tests; a complete CPU network still needs a compiled point-operation DLL.
For an explicit CPU native build, run `Rscript tools/build-windows.R --cpu` and
set `CLOUDWEAVER_NATIVE_DLL` to the reported DLL. The CUDA staging helper requires
its verified CUDA build manifest; it is not the CPU build staging procedure.

The default native distribution target list is
`75-real;80-real;86-real;89-real;90-real;100-real;103-real;120-real;75-virtual`.
The build helper checks NVCC support and the resulting cubin/PTX images. Narrowing
`CLOUDWEAVER_CUDA_ARCHITECTURES` changes coverage. Neither compilation nor toolkit
installation validates every GPU family; run the installer/device checks.

The Windows deployment builder is `installer/windows/build-installer.ps1`.
Supply both model paths. Put unmodified `arbor_1.1.5.tar.gz` and `rlas_1.9.5.tar.gz`
in `tools/upstream/` so corresponding GPL source accompanies their binaries.
The model family directories are `forest_tls_mls` and `wui_als`. DALES remains
the ALS training dataset provenance, not the deployed model family name.

Compact public exports contain at most five extra fields. Internal restart
preparation uses RDS to avoid stock rlas's nine-extra-field selection limitation;
the native prediction reader handles its internal feature LAS. Older rich
outputs may require the original reader or a one-time conversion. Stock rlas
1.9.5 may display an incorrect percentage when reading large LAS 1.4 files;
this cosmetic upstream issue does not affect Arbor's native processing bars.

The Windows release builder writes the small Setup ZIP by default. Publish it with the individual files from the build’s `windows/assets/` directory under the tag in `release.dcf`, or serve those files from a mirror. Add `-Offline` to `installer/windows/build-installer.ps1` to also write disconnected media under the Git-ignored `artifacts/offline/` directory.

The source prepares 0.3.9; publishing is a separate maintainer step. The existing
release asset packer uses Python 3 helpers and the Windows .NET Framework C#
compiler, although package/native compilation and all user workflows do not use
Python. See the full [release checklist](releasing.md) before building. Do not
reuse old package/deployment archives as though they contained the new IVF flag.
