> Provenance: this document describes the predecessor pointnextR core and its recorded runs. cloudweaverR reuses that implementation; see package-validation.md for tests of the independent package and LAS interface.

# DALES validation experiments: measured results

All seven five-epoch screening trials and both ten-epoch confirmation runs completed on Windows/CUDA. The selected recipe cycles three crop banks, uses weighted cross entropy with label smoothing 0.2, retains fixed 3 m grouping radii, and applies no geometric augmentation. K=20 geometric features and the eight XYZ/HAG/anisotropy/normal predictors are unchanged.

## Ten-epoch confirmation

| Recipe | Best epoch | Macro F1 | mIoU | Accuracy |
|---|---:|---:|---:|---:|
| varied_banks | 10 | 55.80% | 45.86% | 87.50% |
| control_fixed_bank | 10 | 52.72% | 43.23% | 87.00% |

Compared with the ten-epoch fixed-bank control, varying banks increased macro F1 by 3.09 percentage points and mIoU by 2.63 percentage points. These are matched validation targets and training budgets, from one seed. They do not establish statistical superiority.

## Five-epoch screening

| Recipe | Macro F1 | mIoU |
|---|---:|---:|
| control_fixed_bank | 45.46% | 36.79% |
| varied_banks | 46.35% | 37.29% |
| less_smoothing | 42.14% | 32.26% |
| geometric_augmentation | 44.71% | 35.00% |
| ce_lovasz | 45.10% | 35.80% |
| focal | 42.16% | 31.98% |
| hierarchical_best_fixed_recipe | 42.12% | 32.87% |

Each screening score is the checkpoint with highest validation macro IoU during five epochs. Confirmation extends the top two recipes to ten epochs; the screening CSV retains its original five-epoch scores even though their best.pt paths now contain the confirmed checkpoints.

## Selected checkpoint by class

| Class | Precision | Recall | F1 | F1 change versus ten-epoch control |
|---|---:|---:|---:|---:|
| ground | 95.17% | 99.14% | 97.12% | -0.27 pp |
| vegetation | 89.49% | 76.42% | 82.44% | 1.88 pp |
| cars | 29.93% | 67.03% | 41.38% | -1.90 pp |
| trucks | NA | 0.00% | 0.00% | 0.00 pp |
| power lines | 64.66% | 91.49% | 75.77% | 9.25 pp |
| fences | 26.89% | 50.61% | 35.12% | -1.64 pp |
| poles | 20.91% | 36.33% | 26.55% | 17.44 pp |
| buildings | 90.86% | 85.43% | 88.06% | -0.06 pp |

Trucks received no predictions: recall and F1 remain zero, while precision is undefined. Ground, cars, fences and buildings did not improve in F1 against the ten-epoch control. The aggregate gain is concentrated in poles, power lines and vegetation.

## Protocol and limits

Only the official training partition was used: 23 spatial training tiles and six validation tiles. The eleven official test tiles were not evaluated for these experiments. Validation uses stratified sampled cores, with original point IDs deduplicated per tile; these scores are not full-cloud official DALES benchmark scores and cannot be directly compared with previously reported test metrics.

The cache audit passed on 2,592 crops from all 29 tiles. Three training banks each contain 736 crops; validation has 384 crops. Inputs have 4,096 points, with at most 2,048 supervised points from an 8 m square core and surrounding context from an 8 m cylinder. Half the centers are uniform points and half use class/instance sampling. Instance IDs never enter the network.

All trials share seed 2026, class weights, batch size two, 368 updates per epoch, AdamW LR 0.01, weight decay 0.0001 and a 100-epoch cosine schedule. Epoch permutations are independent of augmentation. CUDA accumulation may remain nondeterministic. The hierarchical trial repeats the winning fixed-radius five-epoch recipe with [0.375, 0.75, 1.5, 3] m radii.

R CMD check --no-manual --no-vignettes --no-build-vignettes passed on the Windows 11 / RTX 5080 stack (R 4.6.0, torch 0.17.0, LibTorch 2.8.0+cu128). New loss gradients, feature-consistent augmentation, crop-cache isolation, spatial prediction coverage/aggregation and checkpoint resume were tested.

Complete-tile benchmarks for the selected checkpoint have not yet been run. Long training, multiple seeds, reference-weight parity, all eleven complete test tiles and production qualification remain unverified. The package is not production-ready.

Selected checkpoint: dales-work/experiments-v1/trials/varied_banks/best.pt. Detailed scores are in validation-screening.csv, validation-confirmation.csv and trials/varied_banks/validation-per-class.csv.
