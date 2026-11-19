# Controlled 25-epoch PointNeXt-S screen

## Decision summary

The controlled screen supports advancing **rare-class balancing for the Forest
TLS/MLS model** and **density augmentation for the DALES ALS model**. For
inference, three-view probability averaging captures nearly all of the voting
benefit at lower cost than five views.

These are validation-screen decisions, not final model claims. No held-out test
block or test tile was evaluated during arm selection. The Forest split has a
serious cross-cell transfer limitation: training and validation use different
8 m cells, but every validation plot identity also occurs in training. A
plot-held-out or external-site confirmation is required before a long Forest
run is described as transferable.

## Frozen protocol

Both models used a 2x2 factorial design: control, rare-class intervention,
density intervention, and both interventions. Every arm used the same initial
checkpoint within model family, seed, spatial split, 100-epoch cosine schedule,
25 executed epochs, optimizer settings, validation data, and update budget.
Forest arms each completed 1,900 updates; DALES arms each completed 9,200.

The rare intervention selected a class uniformly, then sampled a training block
with at least 16 target points or 0.25% target support. Three independently
sampled banks were used. Class weights followed the effective-number formula
with beta 0.999, using eligible training-block exposure only. Forest rare banks
retained 62-63% unique blocks per bank and all 76 training cells; DALES retained
79-80% unique blocks and all 23 training tiles.

The density intervention retained a random 50-100% of training points and
padded back to a fixed shape with nonsupervised duplicates. Validation was not
altered. Voting averaged probabilities at fixed yaw views; XYZ and DALES normal
vectors were rotated consistently. One, three, and five views were evaluated.

Checkpoint selection was declared in advance as highest single-view validation
macro IoU, with macro F1 as the tie-break. Test data were not used.

## Results

### Forest TLS/MLS

| Arm | Best epoch | Accuracy | Macro F1 | mIoU | Final mIoU | Last-5 mean (SD) | Train-validation IoU gap |
|---|---:|---:|---:|---:|---:|---:|---:|
| Control | 13 | 0.6956 | 0.5229 | 0.4083 | 0.3426 | 0.3821 (0.0226) | 0.0310 |
| Rare | 25 | 0.7012 | **0.5499** | **0.4251** | **0.4251** | 0.3787 (0.0482) | 0.0396 |
| Density | 24 | 0.6993 | 0.5249 | 0.4101 | 0.3914 | 0.3901 (0.0186) | 0.0483 |
| Rare + density | 15 | 0.7023 | 0.5379 | 0.4152 | 0.4105 | **0.3964 (0.0152)** | 0.0223 |

Rare balancing improved best mIoU by 1.68 percentage points and macro F1 by
2.70 points over control. The intended rare class drove much of the macro gain:
coarse woody debris F1 rose from 0 to 0.167. Trunk F1 rose 0.026, foliage 0.008,
and miscellaneous 0.006. Low vegetation fell 0.010 and branches fell 0.009.
Accuracy improved only 0.56 points, illustrating how macro metrics emphasize
the 3,822 CWD validation appearances relative to 1,249,632 foliage appearances.

The control's best-to-final loss was 6.57 mIoU points despite declining training
loss. Rare-only ended at its best, but its last-five standard deviation and
train-validation gap were larger than control. This is mild evidence of higher
variance and repeated-context overfit risk, not a reason to reject the gain.
Density-only added just 0.18 best-mIoU points and widened the gap. Combining
density with rare balancing cost about 16% more time per epoch than rare-only
and reduced best mIoU by 0.99 points.

Three-view voting raised rare-only mIoU from 0.4251 to 0.4268; five views reached
0.4269. The fifth view is not justified by this screen.

### DALES ALS

| Arm | Best epoch | Accuracy | Macro F1 | mIoU | Final mIoU | Last-5 mean (SD) | Train-validation IoU gap |
|---|---:|---:|---:|---:|---:|---:|---:|
| Control | 20 | 0.9101 | 0.7695 | 0.6478 | 0.6437 | 0.6251 (0.0176) | 0.0127 |
| Rare | 20 | 0.9229 | 0.7867 | 0.6734 | 0.6732 | 0.6511 (0.0138) | -0.0415 |
| Density | 25 | **0.9310** | **0.8011** | **0.6942** | **0.6942** | 0.6078 (0.0838) | 0.0186 |
| Rare + density | 17 | 0.9268 | 0.7995 | 0.6902 | 0.6676 | **0.6686 (0.0151)** | -0.0332 |

Density augmentation improved best mIoU by 4.63 percentage points, macro F1 by
3.17 points, and accuracy by 2.09 points over control. F1 changes were ground
+0.001, vegetation +0.040, cars +0.057, trucks +0.081, power lines +0.037,
fences -0.085, poles +0.089, and buildings +0.034. Car recall fell from 0.791
to 0.614 while precision rose from 0.432 to 0.617. Fence precision and recall
both fell. These errors require spatial inspection before deployment.

Density-only won the declared single-view selection rule, but its last-five
standard deviation was high because epochs 21-25 ranged from 0.524 to 0.694.
Rare+density was more stable late and produced the best voted result: 0.7027
mIoU with three views, versus 0.6995 for density-only. Consequently, a prudent
confirmation should carry both DALES density-only and rare+density forward;
if deployment will always use three-view voting, the combined recipe is the
current operational leader.

The negative train-validation gaps for rare and combined DALES arms do not
prove absence of overfit. The 64-block training audit is sampled from the
original distribution, whereas the interventions train on balanced banks; it
can simply be a harder subset. Density-only has the most interpretable gap and
it remains small at 1.86 points.

## Bias, leakage, and transfer risks

- **Single seed:** all arms share one initialization, which isolates treatment
  effects but does not estimate stochastic uncertainty. Small differences need
  confirmation with additional seeds.
- **Validation selection multiplicity:** four arms, 25 checkpoints, and three
  vote counts were inspected on one validation set. Best scores are optimistically
  biased. The held-out test must be opened once, after confirmation is frozen.
- **Forest plot identity leakage risk:** there is no exact cell overlap, but all
  12 Forest validation plot identities and all 17 test plot identities also
  occur in training at other cells. Adjacent cells can share vegetation,
  acquisition geometry, registration artifacts, and preprocessing context.
  This split tests new cells from known plots, not new plots or sensors.
- **Repeated Forest contexts:** eight fixed crops per cell and only 62-63%
  unique blocks in each rare bank lower the effective sample size. Confidence
  intervals based on point appearances would be badly overstated.
- **DALES split:** train and validation have zero tile overlap; 626,305 of
  626,314 supervised validation point appearances are unique. This is cleaner,
  but all tiles remain within one dataset/acquisition domain.
- **Class imbalance and metric sensitivity:** macro IoU/F1 intentionally weight
  rare classes equally. They are appropriate selection targets but can move
  sharply from a small number of correct rare predictions. Accuracy and
  per-class precision/recall must accompany them.
- **Precomputed geometry:** HAG and eigenfeatures are unsupervised and available
  at inference, but they encode acquisition density and terrain-processing
  behavior. Transfer to other scanners, pulse densities, terrain, and forest
  structures remains untested.
- **DALES intensity:** the current contract uses explicitly declared uint16
  calibration. Eight-bit intensity, reflectance, amplitude, or differently
  calibrated sensors must be translated by an explicit contract; per-tile
  min-max inference would leak target-domain distribution and is prohibited.
- **Voting scope:** yaw voting improves rotational robustness within these
  crops. It does not test translation to a new sensor, region, season, or class
  taxonomy.

## Next controlled step before a long run

1. Rebuild the Forest split with entire plot/source identities held out, then
   compare control and rare-only for 25 epochs with at least two seeds.
2. Confirm DALES density-only and rare+density with a second seed or a second
   tile split. Freeze three-view voting before opening the test tile.
3. Inspect DALES fence false positives and car false negatives spatially. If
   they cluster by tile edge, density, or intensity range, fix the sampling or
   feature contract rather than tuning on the same validation set.
4. Only after those confirmations, launch the long schedule from a fresh
   initialization and retain best, latest, and periodic checkpoints.

## Artifacts

- Reproducible driver: `tools/controlled-pointnext-screen.R`
- Figure generator: `tools/make-controlled-screen-figures.R`
- Curves: `docs/figures/controlled-screen-curves.png`
- Summary and class deltas: `docs/figures/controlled-screen-summary.png`
- Raw protocols, histories, checkpoints, metrics, and audits:
  `E:/lidar_temp/cloudweaverR-work/controlled-screen-25`

## Literature basis

The interventions stay within PointNeXt-S. Training/voting choices follow the
PointNeXt ablations and official voting implementation. Effective-number class
weighting follows Cui et al. Sampling and imbalance concerns are also consistent
with published forest point-cloud work.

- Qian et al. (2022), [PointNeXt](https://proceedings.neurips.cc/paper_files/paper/2022/hash/9318763d049edf9a1f2779b2a59911d3-Abstract.html).
- Cui et al. (2019), [Class-Balanced Loss Based on Effective Number of Samples](https://openaccess.thecvf.com/content_CVPR_2019/papers/Cui_Class-Balanced_Loss_Based_on_Effective_Number_of_Samples_CVPR_2019_paper.pdf).
- Bai et al. (2023), [Semantic segmentation of large-scale forest point clouds](https://papers.neurips.cc/paper_files/paper/2023/hash/9708c7d3a0fef3710f33ba05a74e10b3-Abstract-Conference.html).
