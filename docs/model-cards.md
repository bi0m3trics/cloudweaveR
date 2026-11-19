# Included model contracts

| Family | Checkpoint provenance | Classes | Intended input |
|---|---|---|---|
| forest_tls_mls | Original ScanSect 2000-epoch seed-43 weights migrated to native R | 0 ground, 1 low vegetation, 2 trunk, 3 branches, 4 foliage, 5 coarse woody debris, 6 miscellaneous | TLS/MLS in meters |
| wui_als | Best validation checkpoint at epoch 547 of the completed 1000-epoch DALES run | Checkpoint-bound DALES class dictionary | Wildland-urban interface ALS with declared intensity encoding |

Checkpoints and manifests ship in the offline release under `payload/models/`;
they are intentionally absent from Git history. The model manifest/checksum,
feature schema, preprocessing and inference contract travel together. The weaker
100-epoch forest experiment is not the default release checkpoint.

TLS/MLS processing uses native ScanSect-compatible IVF, ground/HAG and features;
the migration was checked for label agreement and native preprocessing parity.
ALS defaults to the 13-channel eigen13 contract and declared uint16 intensity.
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
