# 0.3.9 validation and remaining release work

Prepared on 2026-12-16 from public main commit
`f225e1e548e907b6d49da798a0e17349cfc617d4` (0.3.8), with the reviewed 0.3.9
documentation and optional-IVF changes. Package/model names and old checkpoint
training metadata remain compatible; raw forest inference now defaults to IVF off.

## Checks performed locally

- Fresh-session startup regression: CUDA 13.3, `TORCH_INSTALL=1` and a missing
  runtime were deliberately supplied. Direct `library(cloudweaveR)` and helper
  sourcing left torch unloaded, selected 12.8, started no download and provided
  an explicit neural-runtime error. CPU selection was preserved. Focused source
  regressions passed after the lazy-import change. CUDA point/convolution/model
  feature gradients and native checkpoint save/load equivalence passed on the
  existing matched RTX 5080 runtime/backend. No new Windows installer was built.

- Installed the candidate from source in a separate R library on Windows x64,
  using R 4.6.0, Rtools45, R torch 0.17.0 and the existing LibTorch 2.8.0+cu128
  runtime. No torch download, global library replacement or system setting
  change was needed. The initial sandbox build failed because MSYS process
  objects were unavailable; the normal Windows build completed outside that
  sandbox restriction.
- `Rscript tools/test-source.R` passed the focused native/helper, file I/O,
  packing, ground, inventory, stock-Arbor, DBH, foliage and schema regressions.
  New tests check IVF-off retention of an isolated point and original XYZ/
  intensity/order, IVF-on removal, metadata, same-setting cache reuse, rejection
  of changed flags/old caches, invalid options and CLI parsing.
- `Rscript tools/check-documentation.R` checks local Markdown links/images,
  all Rd syntax, R/example syntax, citation loading and release-version consistency.
- Numerical ABCO/PIPO registration audits are preserved in `inst/validation/`.
  They were measured on 0.3.8 on 2026-12-15; the geometric solver is unchanged.
  See [registration](registration.md) for methods and limits.
- The new LO-1 archive's checksum/extraction and full geometry example were
  exercised with all four scans: 18,182,493 observations, central reference once.
  Assembly regressions check source identity/attributes, transformed coordinates,
  header bounds and rigid-transform orientation/reflection rejection.
- The existing verified native backend passed live CUDA point-operation,
  gradient and convolution-backward checks on RTX 5080 / compute capability 12.0
  using this candidate's R package and matched runtime. This reused the existing
  compiled backend; it is not a rebuilt 0.3.9 installer or testing on all GPUs.

The tests emitted existing CloudCompare fixture warnings about four points with
zero return-number/return-count fields. Some installed binaries report being
built under R 4.6.1 while this machine runs 4.6.0. Neither warning was treated as
evidence of a new semantic or geometry accuracy result. Early new-test fixture
assumptions about minimum LAS size/cache filenames were corrected before the
successful run.

The initially selected user library contained Arbor 1.0.0, not the documented
1.1.5 pin. Final checks use checksum-verified stock Arbor **1.1.5** staged from
the existing release in the isolated test library; the user library was unchanged.
The package now declares/checks the required newer API, including `qsm_treeid`.

The canonical Git-source build passed. Its source tarball includes the example
scripts/citation and excludes the LO-1 ZIP and unpacked LAZ files. The final
`R CMD check --no-manual --no-tests --no-vignettes` completed with **0 errors,
0 warnings and 1 NOTE** for data.table nonstandard-evaluation symbols and torch's
module `self` binding. This check was repeated after the lazy-startup fix. Tests were
skipped only in that package-check invocation; the focused suite was run
separately and passed. The check used a clean staging copy of canonical Git
source to avoid traversing ignored local runtime/release artifacts.

The initial check's stale help signatures, missing CV argument descriptions and
dependency warnings were corrected. A real undefined batch variable in legacy
reference streaming was replaced with the bounded queue and tested in both
reference modes for batching, probability reduction and complete coverage.
These checks do not replace the release tests below.

The LO-1 semantic example also completed on a common 40 m window, retaining
11,492,259 observations. Every retained standard row attribute except terrain
Classification matched its cropped input; prediction ranges/HAG were valid and
semantic pose replay was deterministic. See the [LO-1 evidence](../inst/validation/LO-1/README.md).
Full-file semantic inference was intentionally stopped; it and the full LO-1
inventory example remain unverified. Read warnings were traced to zero return
metadata in the supplied scans and expected reference-grid quantization.

## Torch startup regression checks

With CUDA set to `13.3` and the runtime deliberately absent, source installation
and direct `library(cloudweaveR)` succeeded without downloading a runtime.
Loading the package leaves torch unloaded; neural operations give an explicit
setup error. The source project's `.Rprofile` configures RStudio/pkgload before
they can load torch. Explicit `CUDA="cpu"` remains supported.

On the RTX 5080 with the existing LibTorch 2.8.0+cu128 runtime and compiled native
backend, CUDA point-operation, autograd and convolution checks passed. The
released forest checkpoint loaded, produced finite predictions and feature
gradients, and retained predictions across save/load on each device. Old eager
and new lazy model constructors agreed on CPU and on CUDA separately.

A diagnostic using arbitrary random 256-point input did not establish strict
CPU/CUDA full-model equality: maximum absolute logit difference was 4.182617
(mean 0.08435419; maximum absolute GPU logit 6582.844). The same difference
occurred before the startup refactor. This is not a held-out accuracy test or a
claim of full-model cross-device parity.

## Subsequent 0.3.9 installer validation

The prepared final Windows installer and exact source archive were built and
tested after the source-update checks above. Isolated installation with missing
components, generated activation, both CUDA checkpoints/save-load, and runtime
reuse on repair passed on RTX 5080. The source archive check has 0 errors,
0 warnings and 1 NOTE. See the [installer evidence](../inst/validation/0.3.9-installer/README.md)
for exact hashes, methods and limits. The candidate remains unpublished.

## Not newly verified by this update

- Semantic F1/IoU or class accuracy with default-off IVF on held-out labeled data.
  Existing weights were trained with IVF; retained outliers can change terrain,
  grid origin, feature support and predictions elsewhere. Use `ivf=TRUE` for the
  prior filter choice and assess accuracy before making comparative claims.
- Code signing, pristine Windows VM installation, optional offline ZIP testing,
  or anonymous downloads of unpublished 0.3.9 assets. Local builds and isolated
  installation/repair are now covered by the separate installer evidence above.
- Ampere/Ada testing, other Blackwell devices, and new performance/peak-memory
  benchmarks. Compiled targets do not establish full hardware validation.
- Whole-cloud memory guarantees for large forest preprocessing, full-resolution
  input to the pair-registration API, external survey accuracy, or general
  multi-scan/global-pose-graph registration.
- New training runs, new learned weights, arbitrary Python checkpoint import,
  or validation on new sensors/sites.

Follow [releasing](releasing.md) to build from the reviewed commit and publish
the matching component assets. No commit, push, tag or GitHub release is created
by the documentation preparation itself.
