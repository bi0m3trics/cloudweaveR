# cloudweaveR 0.3.9

- Complete fresh-machine setup with explicit installed runtime/backend/model
  paths, stable activation, installation receipts, prerequisite diagnostics and
  CUDA forward checks for both released models. Add custom destination/asset
  source flags and release provenance/checksum inventories.

- Let source-installed LO-1 semantic examples find weights through
  `CLOUDWEAVER_FOREST_MODEL` or the checkout's model folder as well as release
  activation. Validate model setup before producing input crops/output folders.

- Load torch lazily and create neural module classes only when requested, so
  library(cloudweaveR) and runtime setup work without LibTorch installed. Disable
  implicit torch downloads, select supported CUDA 12.8 before torch loads, retain
  CPU selection and add project-local startup configuration for RStudio/pkgload.
  Runtime discovery checks matching build metadata; actual torch/native checks
  are still required before neural execution. Installer activation now records
  CUDA and automatic-install settings explicitly.

- Prepare documentation and metadata for the public GitHub repository and next
  Windows release. Source, checkpoints and runtime assets remain separate
  distributions. Version 0.3.9 assets must be built and published before the
  corresponding installer URLs can work.
- Make isolated-voxel filtering optional and **off by default** for raw forest
  inference and inventory. Set `ivf=TRUE` to restore the prior 0.01 m / 27-cell
  filter. Record the choice in preprocessing and inventory manifests and reject
  incompatible restart caches, including older forest caches. The released
  weights are unchanged and were trained with IVF; default-off inference has not
  been re-evaluated for semantic accuracy. The 0.04 m model representative grid
  remains unchanged and maps predictions back to all retained source points.
- Document PTD versus training-time CSF, compact output fields, host-memory
  limits, pairwise registration outputs and CPU/GPU boundaries.
- Add Arbor software provenance and citations, a maintainer release checklist,
  CUDA 13.3 troubleshooting, and measured ABCO/PIPO registration validation.
- Ship the maintainer-supplied LO-1 four-scan ZIP in Git, with SHA-256 manifest,
  separate geometry/semantic registration, central-cloud segmentation and
  optional inventory examples. Support a shared XY window; avoid duplicate
  references in four-scan output. Keep raw LAZ files/results ignored and exclude
  the ZIP from the R package. Retire the two obsolete standard examples.
- Correct Python dependency statements: package installation, native compilation
  and R workflows do not require Python; existing maintainer release-archive
  helpers do.
- Correct legacy reference-stream batch flushing to use the crop queue rather
  than an undefined variable. Add CPU regressions for batching, complete coverage
  and probability reduction in both reference modes. Require the Arbor 1.1.5 API,
  including qsm_treeid, and repair older help-usage/argument mismatches.

# cloudweaveR 0.3.8

- Restore historical release notes in the Windows installer and package.
- Windows CI installs RCSF and verifies forest inventory output with both PTD and CSF ground classification.

# cloudweaveR 0.3.7

- Windows setup defaults to the small ZIP and probes existing GPU runtimes before fetching components. The release builder can also produce offline media.
- Clarified that the released WUI weights use only centered XYZ.

# cloudweaveR 0.3.6

- Forest inference uses batch-16 FP32 crop packing and optimized CUDA neighborhood operations. PTD is the default ground classifier. Both ground methods use lidR. CSF uses the RCSF dependency. Use a fresh preprocessing work directory for this release. The full prepared-cloud cache and separate semantic export are optional.
- Fine-tuning adopts the loaded checkpoint feature schema and checks the prepared training and validation data. See the model training guide for scratch training, continuation and held-out evaluation.
- Prediction, inventory, viewing and pairwise registration support LAS, LAZ, TXT, PTX, point-cloud PLY and PCD. CloudCompare supplies the PTX, PLY and PCD readers.
- Forest inventory can write a native CloudCompare scene with the attributed cloud, breast-height bands, tree IDs and measured DBH labels.
- The Windows deployment includes user guides and a multi-architecture CUDA backend. The source tree contains the package, focused regressions, examples and release tooling.

# cloudweaveR 0.3.5

* Rename the R package to cloudweaveR, loaded with library(cloudweaveR).
* Use cloudweaveR naming in progress messages, internal R and C++ functions, help, and developer tools. Older checkpoints and work directories remain readable through isolated disk-format compatibility helpers.

# cloudweaveR 0.3.4

* Install the pinned Windows Torch runtime from R and reuse verified components across releases. Forest and WUI weights are unchanged.

# cloudweaveR 0.3.3

- Ship the evaluated XYZ-only WUI ALS checkpoint and its buffered inference settings. The forest checkpoint is unchanged.

# cloudweaveR 0.3.2

- The public function index covers segmentation, inventory, baseline registration, visualization, and model training. Each exported function has a dedicated help page. Backend operators and development experiments are now internal.
- Semantic registration exports the forest prediction fields for both scans.

# cloudweaveR 0.3.1

TLS/MLS inventory now extends fixed Arbor woody instance IDs through connected
foliage, filling canopy gaps left by the former 0.5-meter direct attachment rule.
Voxel size, gap and maximum path length are adjustable; `foliage_method="nearest"`
retains the earlier behavior. Previously assigned wood/foliage IDs stay fixed.
Higher assignment coverage is not a ground-truth accuracy score.

Use unmodified Arbor 1.1.5 and stock rlas 1.9.5. cloudweaveR owns R adapters for
passage extraction and adjustable native Orbicular DBH fitting. Its DBH tolerance
does not change native QSM cylinders or volume. The default minimum DBH is 1 cm,
with a 0.5 cm minimum radius. A directly measured DBH can remain in the inventory
when QSM volume is unavailable; allometry-only DBH is not accepted as measured.
The dependency APIs and upgrade checks are in `docs/arbor-compatibility.md`.

Forest LAS/LAZ extra fields are exactly `pred_label`, `pred_conf`, `hag`, and
`foliage_prob`; inventory adds `treeID`. Standard LAS attributes remain. Other
extra fields are omitted from public output. Point-level inventory diagnostics
are saved in `point-diagnostics.rds`. Internal feature caches use RDS so stock
rlas's extra-field selection limit does not truncate preprocessing features.

`foliage_prob` is cloudweaveR's averaged forest class-4 probability, not Arbor's
likelihood or instance confidence. `pred_conf` is the winning semantic class
probability. `treeID` combines Arbor's wood IDs and cloudweaveR's foliage extension.

The deployed ALS model family is now `wui_als`; DALES remains its training dataset.
Legacy `dales_als` checkpoint metadata and `pred_confidence` inputs remain readable.
Both models' learned weights, class ordering and preprocessing are unchanged.
WUI ALS exports `pred_label`, `pred_conf`, and `hag`, with no foliage-specific score.

The offline Windows bundle contains stock dependencies, matching source archives,
both models, scripts and documentation. Install into a fresh private library.
The historical LO-03 validation report was an external work artifact, not
included in this source tree. See `docs/arbor-integration.md` for the maintained
inventory contract.

# cloudweaveR 0.3.0

- Add raw-file and classified-LAS inventory functions. cloudweaveR supplies
  semantics/HAG; Arbor supplies seed detection, woody instances and measurements.
- Expose all Arbor parameters, including native QSM RANSAC tolerance in the
  separately versioned Arbor 1.1.5.9001 integration dependency.
- Produce attributed LAS/LAZ and accepted/audited tree CSVs: DBH at 1.37 m,
  highest assigned-point height, lowest attached-foliage crown base and volume.
- Preserve native Arbor progress, semantic labels, confidence and LAS fields.
- Add circular AOI/context and scan-edge handling; keep exclusions auditable.
- Provide a Windows offline bundle and portable inventory example.
- Correct legacy instance bridging to exclude coarse woody debris from woody
  reconstruction. The legacy descriptive metric helper remains separate.
- Keep the forest 2000-epoch seed-43 and DALES best-validation weights unchanged.

# cloudweaveR 0.2.1

- Provide a transferable offline Windows installation and MLS/TLS/ALS script.
- Optimize native forest neighbor collection while retaining ordering/agreement.
- Preserve `pred_conf` for both model families.

The deployment includes rlas 1.9.5.9001 to preserve all extra fields beyond the
first nine and display valid LAS 1.4 read progress.

Development API cleanup: use segment_lidar() for semantic files, view_lidar() for interactive inspection and cloudweaver_wui_schema() for the ALS schema. Frozen cloudweaveR crop replay is a developer utility in tools/forest-cache-parity.R. Pair registration now accepts reference and tobealigned LAS/LAZ paths.
