# cloudweaveR architecture

## Released semantic models (0.3.9 source; unchanged 0.3.8 weights)

Both deployed networks are PointNeXt-S encoder-decoders. The point-operation coordinates are supplied separately from the feature tensor. Each network emits per-point class logits. Tree IDs come from downstream instance processing.

| Checkpoint property | Forest TLS/MLS | WUI ALS |
|---|---|---|
| Trained weights | Forest seed 43, source epoch 2,000, migrated to native torch | DALES XYZ-only, epoch 99 selected from 500 |
| Feature channels, in order | X, Y, Z, hag, Verticality, Linearity, Anisotropy | X, Y, Z |
| Coordinate convention | Localized X/Y/HAG positions. First three features are centered positions, fourth is HAG in meters. All channel scales are 1. | Centered physical XYZ positions in meters. Feature channels are divided by 3. |
| Ball-query radii by encoder stage | 0.10, 0.20, 0.40, 0.80 m | 3, 3, 3, 3 m |
| Head / semantic codes | 7 logits. 0 ground, 1 low vegetation, 2 trunk, 3 branches, 4 foliage, 5 coarse woody debris, 6 other | 8 logits. 1 ground, 2 vegetation, 3 cars, 4 trucks, 5 power lines, 6 fences, 7 poles, 8 buildings |
| Trainable native parameters | 792,135 | 792,040 |
| Training point budget | 16,384 | 4,096 |
| Deployment sampling | First point per 0.04 m X/Y/HAG voxel. 3D nearest-neighbor crops of up to 16,384 around 2 m grid centers. Average probability votes and propagate to source points. | 50 m horizontal cores, 5 m context buffer, 0.15 m sampling. Up to 6,144 core representatives and 8,192 total points. Assign each core point its nearest representative's result. |

**Network layers.** A biased 1×1 convolution projects the input to 32 channels. Four encoder stages produce 64, 128, 256 and 512 channels. Each samples one quarter of the previous stage's points with farthest-point sampling and queries up to 32 neighbors within the stage radius. The local branch concatenates radius-normalized relative XYZ with neighbor features. Two pointwise convolutions map to half and then all of the output channels, with batch normalization on both and ReLU after the first. Max pooling over neighbors, a projected center-feature residual and ReLU produce the stage output.

The four decoder stages interpolate from the three nearest coarse points using normalized inverse-distance weights. Each concatenates the corresponding encoder skip and applies two 1×1 convolution–batch normalization–ReLU layers. Decoder widths are 256, 128, 64 and 32. The head applies a 32→32 pointwise convolution with batch normalization and ReLU, dropout 0.5 and a biased 1×1 classifier. Training and inference use FP32 in the native workflow. Batch size and the C++ crop packer are execution settings.

The SHA-256 values of the verified release files are `2eb4832527ec933aff8eadc4a48bab212f6e41641edfbb913bf36382f053f19e` (forest) and `9b5a633b8c533e414ea6007b488817c5937f4253423b804b79c26b7a75b3be8c` (WUI). Counts above sum trainable tensors in the loaded native modules. The forest migration record also preserves a source count of 797,016. The WUI feature names and stem width identify the deployed XYZ model even though its saved schema carries an older preset label.

[Model implementation](../R/model.R) · [Interpolation](../R/ops.R) · [Forest prediction](../R/prediction.R) · [WUI prediction](../R/wui-blocks.R) · [Training and fine-tuning guide](model-training-guide.md)

## Generic training presets

These are the family-builder defaults for new models.

| Family | Acquisition | Classes | Default predictors | Initial training |
|---|---|---:|---|---:|
| `forest_tls_mls` | TLS/MLS | 7 | XYZ, HAG, verticality, linearity, anisotropy | 100 epochs |
| `wui_als` | ALS | 8 | XYZ, HAG, five eigenfeatures, normals, calibrated intensity | 100 epochs |

The families do not share label codes, feature schemas, crop contracts, or
checkpoints. Every checkpoint embeds its complete model, preprocessing, class,
sampling, and training contracts.

## Runtime boundary

Python and Conda are not dependencies for package installation, native
compilation, model loading, training or inference. The maintainer's existing
Windows release-archive helpers use Python; see [releasing](releasing.md).
The package stack is:

1. R and the `cloudweaveR` API;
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

- Public entry points accept a `lidR::LAS` or input paths, according to their
  help pages. A LAScatalog is not a direct argument to `cloudweaver_segment()`;
  partition/catalog scheduling must be performed by the caller.
- Retain source order within the selected point subset and standard LAS fields.
  Compact published schemas omit unrelated Extra Bytes fields; optional IVF can
  remove forest points. Converted formats retain only supported converter fields.
- Use catalog chunks plus acquisition-appropriate buffers for large ALS
  collections; independent TLS/MLS plots may use independent-file mode.
- Never overwrite the input. Publish validated results transactionally.

### Preprocessing layer

The checkpoint determines learned features and sampling. PTD is the default
forest inference terrain classifier. Select lidR CSF to use training-time cloth
parameters. In 0.3.9, `ivf=FALSE` is the new raw inference default. TRUE restores
the prior filter; weights still carry their historical training metadata. New
default-off semantic accuracy has not been re-evaluated. Use a fresh work directory.

`forest_tls_mls` uses optional isolated-voxel filtering (off by default),
CSF or PTD ground classification, HAG, 0.04 m voxel representatives,
and deterministic 0.10 m covariance features. Verticality is
`1 - abs(normal_z)` and invalid neighborhoods produce zeros.

The released WUI checkpoint takes three features per point: centered X, Y and Z in meters, each divided by 3. Prediction and transfer learning with this checkpoint need no intensity, normals, eigenfeatures or HAG. Source LAS intensity is preserved in the output.

For a new model trained from scratch, the WUI family builder defaults to the experimental `eigen13` schema. Its additional channels include calibrated intensity. Use the saved channel names and order when preparing data for any existing checkpoint.

### Model layer

Both families use the same native PointNeXt-S implementation but have separate
input channels, class heads, sampling radii, and checkpoints. Training,
evaluation, prediction, resume, and transfer learning all use R torch.
The public transfer helper matches family and classes, adopts the checkpoint schema and checks prepared dataset schemas. It carries the source configuration and initializes a fresh optimizer.

### Output layer

Depending on the entry point, outputs include:

- a new LAS/LAZ retaining standard fields of the retained points, with compact
  semantic extra fields (not every input extra dimension);
- `pred_label`, confidence, and optional family-specific probabilities;
- per-file and combined CSV summaries;
- confusion/per-class metrics when truth is present;
- workflow-specific restart/provenance records. Raw forest inventory records the
  effective IVF choice; prediction work metadata distinguishes it from historical
  checkpoint training preprocessing. There is no universal manifest/output set
  shared by every entry point; see each help page.

Forest postprocessing may additionally write tree instance IDs, tree-level CSV
metrics, CloudCompare-friendly scalar fields, and QSM outputs when Arbor is
selected.

## Arbor and lidR integration policy

`lidR` is the primary LAS/LAScatalog integration layer. Its buffered catalog
engine avoids invalid tile-edge processing and provides maintained LAS/LAZ I/O,
ground algorithms, spatial indexing, and forestry operations.

`arbor` is optional for semantic-only prediction and required for the documented
forest inventory. Unmodified Arbor supplies passages, woody instances and QSMs;
cloudweaveR owns the DBH/foliage adapters. These call public APIs and the checked
internal `fit_circloid_cpp()` signature. The internal fitter is an explicit
compatibility boundary, not a stable public Arbor API. See
[compatibility](arbor-compatibility.md) and [references](references.md).

Dependencies retain their own licenses; they do not inherit cloudweaveR's MIT
license. Release bundles must carry corresponding GPL source and notices.
Semantic labels do not identify individual trees. Pairwise registration is
described separately in [registration](registration.md).

