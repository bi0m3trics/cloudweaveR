# Contributing

Use a small branch and describe the input, changed behavior and validation.
Please keep semantics/preprocessing changes separate from training experiments.

## Source checks

Install R, its compiler toolchain, DESCRIPTION dependencies, `testthat`, `lidR`,
`geometry`, `sf` and `data.table`. Install unmodified pinned Arbor with:

```r
source("tools/install-arbor.R")
install_arbor_github()
```

Then install cloudweaverR and run the focused regression suite:

```sh
R CMD INSTALL .
Rscript tools/test-source.R
```

GitHub Actions runs these source/native-helper/inventory edge-case checks on
Windows. It does not train models or certify CUDA hardware. A CUDA or prediction
change additionally requires `pointnext_gpu_check()` and representative raw-file
prediction with fixed checkpoints, comparing labels, HAG and confidence. Native
backend build instructions are in `docs/source-install.md`.

Use the release validation records as evidence, not as substitutes for new tests
when behavior changes. Do not commit clouds, trained weights, personal R
libraries, runtimes or generated releases. Small deterministic test fixtures and
summary benchmark CSVs may be committed. Keep model provenance and third-party
notices with any redistribution.

The scripts under `tools/` also contain historical experiment drivers with local
paths. Only the documented install/build/test entry points are portable workflows.
