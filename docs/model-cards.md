# Included model contracts

| Family | Checkpoint provenance | Classes | Intended input |
|---|---|---|---|
| forest_tls_mls | Original ScanSect 2000-epoch seed-43 weights migrated to native R | 0 ground, 1 low vegetation, 2 trunk, 3 branches, 4 foliage, 5 coarse woody debris, 6 miscellaneous | TLS/MLS in meters |
| wui_als | Epoch 99 of the 500-epoch XYZ-only PointNeXt-S run | DALES classes 1 through 8 | WUI ALS in meters |

Checkpoints and manifests ship in the offline release under `payload/models/`;
they are intentionally absent from Git history. The model manifest/checksum,
feature schema, preprocessing and inference contract travel together. The weaker
100-epoch forest experiment is not the default release checkpoint.

TLS/MLS processing uses native ScanSect-compatible IVF, ground/HAG and features;
the migration was checked for label agreement and native preprocessing parity.
The released WUI PointNeXt-S checkpoint uses centered XYZ coordinates in meters. Each 50-meter core uses a 5-meter buffer and an 8,192-point cap. The model adds pred_label and pred_conf. Source intensity is preserved. Epoch 99 was selected by validation mIoU from the completed 500-epoch DALES run. Full-resolution evaluation across all 11 official test tiles yielded 62.73% mean IoU and 95.33% overall accuracy.
Set the correct sensor encoding explicitly; do not infer it from a file maximum.

`pred_conf` is retained for both families. It is the model's predicted score,
not a field-calibrated probability or a substitute for review at new sites.
Arbor measurements inherit segmentation, coverage and fitting limitations. Trees
excluded from the accepted inventory remain in `trees-audit.csv`.

Validation records: `docs/arbor-validation.md`, `docs/package-validation.md` and
the release's validation artifacts. Model files are not required to run source
regression CI. Training data is not redistributed in the source repository.

The canonical ALS family is **wui_als**. It targets wildland-urban interface
point classification using the eight learned classes: ground, vegetation, cars,
trucks, power lines, fences, poles and buildings. It was trained on **DALES**;
the rename does not claim validation on new sensors/sites. Existing `dales_als`
checkpoint metadata is accepted and normalized on load. New bundles use WUI
names; model tensors, class order and preprocessing are unchanged.

Forest `foliage_prob` is the averaged **CloudWeaver class-4 probability**, using
the migrated ScanSect forest checkpoint. It is not Arbor's likelihood or an
instance-assignment score. `pred_conf` is the winning-class probability. WUI ALS
has vegetation, not a distinct foliage class, and exports no foliage probability.

## Geometry-only WUI candidate

The development `geometry12` preset uses local XYZ, HAG, linearity, planarity,
sphericity, anisotropy, verticality, and three normal components. It does not
use intensity, return counts, point counts, spacing, or density as predictors.
The released `eigen13` model remains unchanged until the new candidate is evaluated.

`tools/train-wui-geometry12.R` projects the existing DALES crop banks onto these
12 channels and trains from random initialization, preserving tile-level splits,
labels, masks, crops, and class weights. The original intensity-trained weights
are not reused. Validation macro IoU selects the best checkpoint.

Spatial balancing and random-retention augmentation remain enabled. They are
sampling methods, not density predictor channels. Cached shape features are
not recomputed after random thinning; this augmentation alone does not simulate
all effects of a different sensor. Geometry and HAG still depend on coverage,
neighborhood support, and ground estimation. No cross-dataset robustness is
claimed until the candidate is checked on held-out DALES and external ALS data.

Example: `Rscript tools/train-wui-geometry12.R PREPARED_RDS NEW_RUN_DIRECTORY 100 train`.
Use a new directory for a different epoch/scheduler configuration. The saved
protocol binds the schema, crop source hash, initialization, seed, and duration.
