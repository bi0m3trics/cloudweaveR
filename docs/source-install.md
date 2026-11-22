# Source installation

Ordinary Windows users can use the offline release without compilers. Source
installation needs R and its compiler toolchain; trained weights, Torch runtime
and the CUDA backend are separate from the Git repository.

```r
install.packages(c("torch","Rcpp","RcppEigen","digest","jsonlite","lidR",
  "rlas","RCSF","geometry","data.table","terra","sf","ps","processx","testthat"))
Sys.setenv(CUDA="cpu") # CPU tests; deployed GPU runtime is CUDA 12.8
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

For a Windows CUDA source build, follow `docs/windows.md` and run
`tools/build-windows.R`, then `tools/stage-native.R`. Reinstall and load the forest checkpoint with
`cloudweaverR::cloudweaver_load_model("models/forest_tls_mls/best.pt", device = "cuda")` in a fresh R session. Compiled GPU targets
are not a substitute for hardware validation. Linux/macOS full prediction is
not certified by the Windows tests.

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
