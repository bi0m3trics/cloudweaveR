# Included model contracts

| Family | Checkpoint provenance | Classes | Intended input |
|---|---|---|---|
| forest_tls_mls | Original cloudweaveR 2000-epoch seed-43 weights migrated to native R | 0 ground, 1 low vegetation, 2 trunk, 3 branches, 4 foliage, 5 coarse woody debris, 6 miscellaneous | TLS/MLS in meters |
| wui_als | Epoch 99 of the 500-epoch XYZ-only PointNeXt-S run | DALES classes 1 through 8 | WUI ALS in meters |

Checkpoints and manifests install under the versioned `models/` directory;
they are intentionally absent from Git history. The model manifest/checksum,
feature schema, preprocessing and inference contract travel together. The weaker
100-epoch forest experiment is not the default release checkpoint.

TLS/MLS processing uses native cloudweaveR IVF, ground/HAG and features;
the migration was checked for label agreement and native preprocessing parity.
The released WUI PointNeXt-S checkpoint uses centered XYZ coordinates in meters. Each 50-meter core uses a 5-meter buffer and an 8,192-point cap. The model adds pred_label and pred_conf. Intensity is preserved as a source attribute and is never a predictor for these weights. Epoch 99 was selected by validation mIoU from the completed 500-epoch DALES run. Full-resolution evaluation across all 11 official test tiles yielded 62.73% mean IoU and 95.33% overall accuracy.
For experimental WUI models that use intensity, declare the sensor encoding explicitly.

`pred_conf` is retained for both families. It is the model's predicted score,
not a field-calibrated probability or a substitute for review at new sites.
Arbor measurements inherit segmentation, coverage and fitting limitations. Trees
excluded from the accepted inventory remain in `trees-audit.csv`.

Model files are not required to run source
regression CI. Training data is not redistributed in the source repository.

The canonical ALS family is **wui_als**. It targets wildland-urban interface
point classification using the eight learned classes: ground, vegetation, cars,
trucks, power lines, fences, poles and buildings. It was trained on **DALES**;
the rename does not claim validation on new sensors/sites. Existing `dales_als`
checkpoint metadata is accepted and normalized on load. New bundles use WUI
names; model tensors, class order and preprocessing are unchanged.

Forest `foliage_prob` is the averaged **cloudweaveR class-4 probability**, using
the migrated cloudweaveR forest checkpoint. It is not Arbor's likelihood or an
instance-assignment score. `pred_conf` is the winning-class probability. WUI ALS
has vegetation, not a distinct foliage class, and exports no foliage probability.
