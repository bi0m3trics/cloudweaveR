> Provenance: this document describes the predecessor pointnextR core and its recorded runs. cloudweaverR reuses that implementation; see package-validation.md for tests of the independent package and LAS interface.

# DALES run report

Converted and feature-processed all 40 tiles (492,166,718 points). Original PLYs are unchanged.

Predictors:crop-centered XYZ, HAG, anisotropy and PCA normals. Geometry uses k=20; the model uses fixed 3 m ball queries at all four encoder stages (maximum 32 neighbors).

Ground QA over all tiles:precision 0.9576, recall 0.9364. Reference labels were used for QA only.
Median tile preprocessing 26.54 s; total tile CPU pipeline elapsed sums 1086.68 s across two workers. Peak observed worker working set 6208.8 MiB.
Signed HAG range across all points: -6.87039 to 122.34047 m. Negative values are retained.

HAG:CSF ground; lowest-ground point per1m cell;0.5m TIN raster; lidR::height_above_ground. Normals/anisotropy share a native KD-tree and Eigen fixed3x3 direct eigensystem.

Provenance audit passed on all 40 files:point counts and all semantic-class histograms match converted input, and HAG quantile endpoints match stored ranges. The QA-v1 outputs were invalidated and excluded; this run uses corrected version2 only.

## Initial model result

Trained 5 initial epochs on 1472 class-balanced crops from 23 training tiles; 384 validation crops from 6 separate training tiles. Best checkpoint epoch 5, validation mIoU 0.4914. The saved scheduler retains the original 100-epoch horizon for resume.
Held-out evaluation on 704 sampled test crops:accuracy 0.9478, macro F1 0.5588, mIoU 0.4733 (2,883,584 labeled point appearances).

**These are cropped test results, not full-cloud official DALES benchmark scores. The model is an initial baseline, not a production-qualified classifier.**

| Class | Precision | Recall | F1 | IoU |
|---|---:|---:|---:|---:|
| ground | 0.9796 | 0.9766 | 0.9781 | 0.9571 |
| vegetation | 0.9274 | 0.9395 | 0.9334 | 0.8751 |
| cars | 0.4155 | 0.7904 | 0.5447 | 0.3742 |
| trucks | NA | 0.0000 | 0.0000 | 0.0000 |
| power lines | 0.3870 | 0.8847 | 0.5385 | 0.3684 |
| fences | 0.6395 | 0.3125 | 0.4198 | 0.2657 |
| poles | 0.0711 | 0.3596 | 0.1187 | 0.0631 |
| buildings | 0.9657 | 0.9111 | 0.9376 | 0.8826 |

Checkpoints: model/best.pt and model/latest.pt. Feature/crop manifests preserve original tile split and PointID. Heldout-crop predictions are in model/heldout-crop-predictions.csv. Complete-tile evaluation is reported separately below when available; evaluation of all11 complete official test tiles remains unverified.

The initial model predicts no trucks and is weak on poles. High overall accuracy is dominated by common classes. More training and class-specific improvements are needed.

## Complete held-out tile

Tile 5100_54440_new: 11,331,760 unique original points; accuracy 0.9543, macro F1 0.5148, mIoU 0.4433. This is one complete test tile, not the full DALES test benchmark.
Prediction from feature LAZ: 338.54 s, 33472 points/s. Peak process working set 1383.5 MiB; end private commit 4628.2 MiB. Peak torch GPU allocated 428.7 MiB, reserved 446.0 MiB (driver/context memory excluded).
Stream phases: 70.23 s preprocessing/spooling; 185.38 s prediction; 18.42 s reduction; 49.04 s CSV output. Outer timing also includes source hash and LAZ decompression. Earlier ground/HAG/geometry feature computation took 25.61 s for this tile and is excluded from prediction time.

Protocol: Windows11, Intel i7-14700F, RTX5080 16GB, R4.6.0, torch0.17.0/LibTorch2.8.0+cu128, driver616.92. Float32;8 features/classes; batch2;4096-point crops;16m XY tiles;3m halo;point overlap0.25;reader32768;uniform probability averaging. One measured pass in a fresh process after one4096-point model warmup, CUDA synchronization before/after timing. Disk cache uncontrolled. Pipeline buffer estimate108MiB is not total-process memory. Prediction was the largest measured phase.

Independent audit passed for every point: sequential original PointID, valid labels/confidence, positive coverage, finite stored predictors, unit-or-zero normals, and stored HAG range matching preprocessing metadata. Minimum coverage was1. Results are in full-tile/measured.csv, per-class.csv, confusion.csv and the tile predictions.csv.

R CMD check --no-manual --no-vignettes --no-build-vignettes passed on Windows/CUDA. CPU/CUDA operation and gradient tests, tiny synthetic overfit, save/load/resume, DALES feature/provenance checks and streamed overlap/coverage tests passed. Official reference-weight parity, all11 full test tiles, extended training and production qualification remain unverified.
