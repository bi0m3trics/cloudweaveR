# Selected PointNeXt-S models at 100 epochs

## Outcome

The Forest rare-balanced run converged, but did not improve on the previous
100-epoch Forest model. The DALES density-augmented run improved substantially
and remained stable late in training.

| Model | Best epoch | Accuracy | Macro F1 | mIoU | Epoch-100 mIoU | 3-view mIoU |
|---|---:|---:|---:|---:|---:|---:|
| Forest rare-balanced | 25 | 0.7012 | 0.5499 | 0.4251 | 0.4172 | 0.4268 |
| DALES density-augmented | 91 | 0.9446 | 0.8463 | 0.7517 | 0.7391 | 0.7552 |

Both runs resumed their exact epoch-25 optimizer, scheduler, RNG, data-bank,
and model states. Forest completed 7,600 updates in 2,821 recorded seconds;
DALES completed 36,800 updates in 6,510 seconds. The schedule horizon was 100
epochs from the beginning, so these are valid continuations rather than
learning-rate restarts.

## Forest TLS/MLS

The rare-balanced model peaked at epoch 25 and never improved thereafter.
Epochs 55-100 formed a stable plateau around 0.41-0.42 mIoU while training loss
continued to fall. This is diminishing generalization return, not a reason to
extend the unchanged recipe to 1,000 or 2,000 epochs.

Compared with the earlier native Forest 100-epoch model (best epoch 83), the
rare-balanced model changed:

| Metric | Earlier Forest | Rare-balanced | Change |
|---|---:|---:|---:|
| Accuracy | 0.7063 | 0.7012 | -0.0052 |
| Macro F1 | 0.5573 | 0.5499 | -0.0075 |
| mIoU | 0.4328 | 0.4251 | -0.0077 |

Rare balancing increased CWD F1 from 0.1556 to 0.1672, but branch F1 declined
from 0.4028 to 0.3623. Ground, low vegetation, trunk, and miscellaneous also
declined slightly; foliage was unchanged. The intervention solved part of the
rare-class problem at the cost of broader semantic performance.

The best rare-balanced checkpoint remains useful for external visual testing,
especially for CWD behavior. Internal scores must remain labeled as known-plot,
new-cell performance because plot identities overlap across the Forest split.

**Decision:** do not launch a 1,000-2,000 epoch Forest run with this exact
recipe. First predict a genuinely new scan and visually inspect trunk/branch,
CWD, ground, and foliage boundaries. Ideally label a small stratified sample
from that scan. If a longer training experiment follows, change the sampling or
feature/data design and use a plot-held-out split rather than only adding
epochs.

## DALES ALS

The density-augmented model continued improving well after epoch 25. Its best
curve advanced at epochs 32, 48, 52, 57, 59, 62, 68, 80, 82, and 91. Epochs
80-100 remained on a stable high plateau rather than collapsing.

Compared with the earlier eigen13 100-epoch model (also best at epoch 91):

| Metric | Earlier eigen13 | Density-augmented | Change |
|---|---:|---:|---:|
| Accuracy | 0.9401 | 0.9446 | +0.0045 |
| Macro F1 | 0.8259 | 0.8463 | +0.0205 |
| mIoU | 0.7241 | 0.7517 | +0.0276 |

Per-class F1 changes were ground -0.0004, vegetation +0.0005, cars -0.0297,
trucks +0.0572, power lines +0.0195, fences +0.0594, poles +0.0422, and
buildings +0.0153. Density augmentation substantially improved the sparse
infrastructure classes and corrected the short-screen fence loss, but car F1
declined and should be inspected spatially.

Probability averaging raised mIoU from 0.7517 to 0.7552 with three views and
0.7566 with five. Three views remain the practical default; the fifth view adds
only 0.14 percentage points.

**Decision:** DALES merits a longer controlled experiment. Do not resume the
current checkpoint as a nominal 1,000-epoch run: its cosine schedule has already
finished at the 100-epoch minimum learning rate. Start a fresh run with the
longer horizon declared at initialization. A 250- or 500-epoch milestone is a
safer next gate than jumping directly to 1,000-2,000; retain checkpoints at
100/250/500 and stop if validation, external visual behavior, or car performance
degrades.

## Validation limitations

- No independent external Forest labels exist. Visual review on a new dataset
  can detect obvious transfer failures, but it cannot measure precision, recall,
  or subtle systematic bias.
- Forest internal partitions use distinct cells from overlapping plot
  identities; their scores are optimistic for new-plot transfer.
- DALES uses disjoint train/validation tiles, but remains one dataset, sensor,
  geography, and intensity convention.
- Both comparisons use one seed and repeatedly select checkpoints on the same
  validation data. External predictions should be made before further tuning.

## Artifacts

- Forest best checkpoint:
  `E:/lidar_temp/cloudweaverR-work/controlled-screen-25/forest/arms/rare/checkpoints/best.pt`
- DALES best checkpoint:
  `E:/lidar_temp/cloudweaverR-work/controlled-screen-25/dales/arms/density/checkpoints/best.pt`
- Preserved epoch-25 checkpoints use `best-through-025.pt` and
  `latest-025.pt` in the corresponding checkpoint directories.
- Complete 100-epoch summaries, class tables, voting metrics, and histories use
  the `-100` suffix in each selected arm and experiment root.
- Figures: `docs/figures/selected-100-training-curves.png` and
  `docs/figures/selected-100-class-comparison.png`.
