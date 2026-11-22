# ScanSect and DALES migration plan

## Source baselines

- Native runtime and DALES workflow: `E:/lidar_temp/DALESObjects/cloudweaveR`.
- Forest model, taxonomy, preprocessing, and downstream metrics:
  `C:/GitHubRepos/scansect_github`.
- Forest training sources: the existing reformatted ForestSemantic and
  SegmentedForests corpus and recorded spatial splits.
- DALES training sources: the existing DALES Objects conversion, feature, crop,
  and split manifests.

Large datasets and trained weights remain external to Git. The repository stores
only schemas, manifests, hashes, small fixtures, source code, and reproducible
commands.

## Work packages

### 1. Package foundation

- Rename the independent package to `cloudweaverR`.
- Retain native PointNeXt-S, training, prediction, streaming, LAS, and Windows
  binary infrastructure.
- Register `forest_tls_mls` and `wui_als` as separate model families.
- Add contract tests that reject cross-family models and data.

### 2. Native ScanSect preprocessing

- Port the exact deterministic radius covariance contract for verticality,
  linearity, and anisotropy into the C++/CUDA backend.
- Reuse maintained lidR CSF/PTD and HAG where behavior is appropriate; preserve
  the known-good ScanSect staged publication and journaling semantics.
- Port IVF, voxel representative mapping, spatial cells, and crop generation.
- Verify feature parity against frozen ScanSect fixtures before training.

Implemented: deterministic metric covariance, native 27-voxel IVF, lidR
CSF/PTD/TIN HAG, frozen-cache import, native crop preparation, caller-selected
staging, cross-volume destination-side validation, and protected publication.

### 3. Native forest model

- Build the seven-input, seven-class PointNeXt-S model.
- Convert existing crop caches only when their manifests prove compatible;
  otherwise regenerate them from the source LAS/LAZ data.
- Train an initial 100-epoch model and evaluate on unchanged spatial holdouts.

### 4. DALES model

- Preserve the native nine-input intensity model as the initial ALS baseline.
- Rebuild/validate crop manifests under the new package identity.
- Train an initial 100-epoch model with tile-level holdouts.

### 5. Unified public workflows

- `cloudweaver_train()` and `cloudweaver_transfer()`.
- `cloudweaver_predict()` for LAS, LAZ, vectors, and LAScatalogs.
- `cloudweaver_process()` for preprocessing through semantic outputs.
- Transactional LAS/LAZ plus CSV/provenance outputs.
- Optional Arbor instances/QSM and native forest metrics.

Earlier development entry points included `cloudweaver_process()`,
`cloudweaver_preprocess_forest()`, `cloudweaver_arbor_instances()`, and
`cloudweaver_forest_metrics()`. Arbor QSM remains opt-in and is not substituted
for learned semantics.

### 6. Distribution

- Windows binary with broad Turing/Ampere/Ada/Hopper/Blackwell targets.
- Runtime and GPU diagnostics.
- Model bundles kept separate from package binaries and checksum-bound.
- Clean-machine verification without Python or Conda.

## Initial definition of done

The structure phase is complete when both model specifications parse and test,
the package builds under its new identity, existing native CPU tests run, and
the migration matrix identifies every ScanSect Python backend and its planned
native/lidR/Arbor replacement. Training begins only after feature and split
contracts pass.

