# cloudweaverR architecture

## TL;DR

`cloudweaverR` is an R package for Python-free PointNeXt-S training and
inference on LAS/LAZ point clouds. R defines the models and workflows; R torch,
LibTorch, and the package's C++/CUDA extension execute tensor and point-cloud
operations. Two separately versioned model families share one runtime:

| Family | Acquisition | Classes | Default predictors | Initial training |
|---|---|---:|---|---:|
| `forest_tls_mls` | TLS/MLS | 7 | XYZ, HAG, verticality, linearity, anisotropy | 100 epochs |
| `wui_als` | ALS | 8 | XYZ, HAG, five eigenfeatures, normals, calibrated intensity | 100 epochs |

The families do not share label codes, feature schemas, crop contracts, or
checkpoints. Every checkpoint embeds its complete model, preprocessing, class,
sampling, and training contracts.

## Runtime boundary

Python and Conda are not runtime or build dependencies. The supported stack is:

1. R and the `cloudweaverR` API;
2. R torch/Lantern and LibTorch for the network and optimizers;
3. a compiled C++/CUDA extension for FPS, neighborhood search, grouping,
   interpolation, geometric features, and bounded LAS helpers;
4. `lidR`/`rlas` for standard LAS/LAZ objects, attributes, catalogs, and I/O;
5. optional `arbor` integration for its maintained MLS/TLS rule-based ground,
   semantic, instance, and QSM workflows.

Binary users should not need Python, Conda, Visual Studio, CMake, Rtools, or a
CUDA toolkit. They do need compatible R, R torch/LibTorch, the Microsoft Visual
C++ runtime, and an NVIDIA driver. Source builders need the matching native
toolchains.

## Pipeline layers

### Input and catalog layer

- Accept a `lidR::LAS`, one LAS/LAZ path, a vector of paths, or a
  `lidR::LAScatalog`.
- Preserve source point order, header metadata, CRS, classifications, standard
  fields, and scalar Extra Bytes fields.
- Use catalog chunks plus acquisition-appropriate buffers for large ALS
  collections; independent TLS/MLS plots may use independent-file mode.
- Never overwrite the input. Publish validated results transactionally.

### Preprocessing layer

The checkpoint chooses preprocessing; callers cannot silently substitute a
different recipe.

`forest_tls_mls` retains the ScanSect contract: optional isolated-voxel
filtering, CSF or PTD ground classification, HAG, 0.04 m voxel representatives,
and deterministic 0.10 m covariance features. Verticality is
`1 - abs(normal_z)` and invalid neighborhoods produce zeros.

`wui_als` defaults to the `eigen13` contract: local XYZ, HAG, linearity,
planarity, sphericity, anisotropy, verticality, the three normal components,
and a standardized intensity channel. Geometry uses the density-balanced
physical cube so local oversampling does not dominate covariance. Invalid
normals and their derived verticality are zeroed and accompanied by validity
fields during preprocessing.

Intensity is not physically comparable merely because it occupies the LAS
`Intensity` field. Every DALES model contract declares the source field,
encoding (`uint8`, `uint16`, unit interval, reflectance, or a custom range),
calibration bounds, and whether out-of-range values fail or clip. Automatic
range inference is forbidden. The translator emits `IntensityNormalized` on
`[0,1]`, while the source values remain available for provenance. A
reflectance-like channel needs documented bounds; it cannot silently pass
through a uint16 contract. The earlier `intensity9` schema remains a fixed
uint16 control for reproducing legacy experiments.

### Model layer

Both families use the same native PointNeXt-S implementation but have separate
input channels, class heads, sampling radii, and checkpoints. Training,
evaluation, prediction, resume, and transfer learning all use R torch.
Transfer learning is allowed only when an explicit adapter maps feature and
class contracts; exact-contract continuation remains the default.

### Output layer

Each prediction writes:

- a new LAS/LAZ retaining all source fields;
- `pred_label`, confidence, and optional family-specific probabilities;
- per-file and combined CSV summaries;
- confusion/per-class metrics when truth is present;
- a provenance manifest containing source/model hashes and the complete
  preprocessing contract.

Forest postprocessing may additionally write tree instance IDs, tree-level CSV
metrics, CloudCompare-friendly scalar fields, and QSM outputs when Arbor is
selected.

## Arbor and lidR integration policy

`lidR` is the primary LAS/LAScatalog integration layer. Its buffered catalog
engine avoids invalid tile-edge processing and provides maintained LAS/LAZ I/O,
ground algorithms, spatial indexing, and forestry operations.

`arbor` is an optional dependency for MLS/TLS classical segmentation and QSM.
Its outputs can be used as an alternative workflow, model features, instance
seeds, or a comparison/ensemble source. Arbor is not treated as a drop-in
replacement for learned seven-class semantics or ALS classification.

Both packages are GPL-licensed. cloudweaverR will call their public APIs and
declare dependencies; source will not be copied without an explicit license
and attribution review.

## Qualification gates

No model is called production-ready until it passes:

1. schema, label, split-leakage, and point-order tests;
2. CPU/CUDA point-operation agreement;
3. synthetic LAS and LAZ round trips;
4. interruption/retry and transactional publication tests;
5. held-out site/tile metrics for the correct acquisition family;
6. prediction coverage and bounded-memory tests;
7. cross-machine Windows binary installation and supported-GPU execution.

The first training milestone is 100 epochs for each family. Those runs are
qualification baselines, not automatically the final production checkpoints.

