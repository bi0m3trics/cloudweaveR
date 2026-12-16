# cloudweaveR 0.3.9

Native R semantic segmentation, forest inventory and pairwise scan registration
for Windows x64. This release keeps the existing forest TLS/MLS and WUI ALS
weights; it does not report new training or held-out semantic accuracy.

## Installation

Install 64-bit R 4.6.x, a compatible NVIDIA driver and Microsoft Visual C++ x64
Redistributable. Extract the Windows Setup ZIP and run
`cloudweaveR-Setup.exe install`. Setup installs the R package/dependencies,
matched Torch runtime, C++/CUDA backend and both checkpoints, checks hashes, and
tests CUDA/autograd/convolution plus a forward pass for each model. It creates
activation scripts and an installation receipt. No Python, CUDA toolkit or
compilers are needed for ordinary binary use. Setup does not silently install
system prerequisites.

In a fresh R session:

```r
source(file.path(Sys.getenv("LOCALAPPDATA"), "cloudweaveR", "activate.R"))
forest_checkpoint <- Sys.getenv("CLOUDWEAVER_FOREST_MODEL")
wui_checkpoint <- Sys.getenv("CLOUDWEAVER_WUI_MODEL")
```

The small Setup ZIP downloads missing release components. All component archives
must be published alongside it. Offline media includes those assets. Use
`--install-root`, `--asset-source`, `--rscript` and `--log` for custom setup;
activate using the printed path for a nondefault root.

## Changes

- Fresh-machine activation configures runtime, backend and both checkpoints;
  package loading is lazy and no longer starts Torch downloads or selects the
  unsupported CUDA 13.3 runtime.
- IVF is optional and **off by default** for raw forest workflows. Use
  `ivf=TRUE` for the prior 1 cm isolated-return filter. The separate 4 cm model
  representative grid is unchanged. Existing weights were trained with IVF;
  accuracy with the new default requires assessment.
- LO-1 examples in the public repository cover geometry registration, semantic
  registration, segmentation and optional inventory. The four-scan ZIP remains
  outside the small installer/R package. A shared spatial window permits faster
  comparisons. Semantic setup is checked before crops/output are created.
- Updated public installation/training/registration/release guides, Arbor
  references, retained-field and memory-limit documentation, restart safeguards,
  and legacy reference-stream batching regressions.

## Validation and limitations

See the accompanying build/installation report and `PROVENANCE.json` for actual
tests, hashes and source state. The local Windows test platform is RTX 5080
(Blackwell), R torch 0.17.0 / LibTorch 2.8.0+cu128. Ampere/Ada and other Blackwell
devices require live installer checks; compiled targets alone do not certify
them. A clean Windows VM and anonymous online installation after publication
remain separate release checks unless explicitly recorded as passed.

Forest preprocessing and pair registration hold substantial point data in host
memory; bounded model crops do not guarantee whole-workflow bounded RAM. There
are no new semantic F1/IoU claims. Strict full-model CPU/CUDA numerical parity
has not been established. The maintainer archive builder uses Python helpers;
the installed R workflows do not. Consult NEWS and the guides for full details.
