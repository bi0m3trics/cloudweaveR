# DALES Objects workflow
Input inventory:29 train tiles,11 test tiles,492,166,718 points. Original PLY files remain unchanged. Files are binary little-endian XYZ float32 plus intensity/sem_class/ins_class int32. Local XYZ are retained; no CRS or global offsets are inferred from filenames.

## Outputs and provenance
pointnext_convert_dales writes LAS1.2 format0 in split-preserving folders. XYZ scale defaults1e-5m (maximum quantization error5 micrometers; no precision beyond the original float32 is claimed). SemClass, InsClass and RawIntensity preserve original int32 values, and PointID preserves the original1-based record ordinal as an exact double. Standard Intensity is clipped to uint16 when needed; RawIntensity is lossless. PLY has no return metadata, so LAS return fields are explicitly1of1 and ground classification uses last_returns=FALSE. LAS Classification initially1 and later2 only for estimated ground; it never stores DALES semantic labels. Input SHA256, count/histogram/timing and configuration are saved beside each output.

## Ground and HAG
Default estimated ground:lidR::classify_ground with csf(sloop_smooth=FALSE,class_threshold=.5,cloth_resolution=1,rigidness=2,iterations=500). PTD is also selectable through lidR::ptd with explicit ground_args. Neither algorithm receives SemClass or InsClass as predictors. Reference ground labels are used only to report QA precision/recall.

Fast default HAG:retain the lowest estimated-ground point in each1m XY cell, interpolate a0.5m terrain raster using lidR::tin, then call lidR::height_above_ground(las,dtm). The original Z is restored by lidR, and hag is an extra dimension. Raster resolution/thinning are explicit controls, not an assertion of exact per-point TIN equivalence. The slower direct knnidw path is also available. Negative HAG values remain signed and are reported for QA, not silently clipped. lidR may use nearest-neighbor extrapolation outside supported terrain; inspect warnings and HAG distributions.

## Anisotropy and normals
Per user choice:20 nearest neighbors in original3D XYZ, including the query point. One nanoflann KD-tree is shared by both features, with one covariance/eigensystem per point. Sample covariance yields anisotropy=(lambda_max-lambda_min)/lambda_max, matching the pinned arbor formula. Eigen's fixed3x3 computeDirect uses the analytical eigensystem path. Normals are the smallest-eigenvalue eigenvector, matching the PCA definition in pinned spanner. Spanner's referenced neighborhood is a sphere; here kNN20 is the deliberate requested neighborhood. Normals are oriented toward positive Z, with a canonical horizontal sign, to remove arbitrary eigenvector sign flips. Coincident or non-unique normals are zero and NormalValid records invalid cases. GeomRadius records the distance to the20th neighbor.

Reference source commits:arbor c714348e61950ad2e4172ac662c8ffbfefd6639b; spanner5abaca343dfdd1bda3c5d9240fa1c8d886f53f2b; lidR b3c67d6d19cfe68e18563ae2a446e7b4bc914d7c. Their GPL implementation code was inspected, not copied. This is an independent covariance/PCA implementation using Eigen and BSD-licensed nanoflann1.6.3 (license in inst/COPYRIGHTS). Independent R covariance/eigenvector fixtures verify values/sign-independent orientation. Full binary parity with the packages is not claimed.

Features are computed independently per original tile. Because global georeferencing is unavailable, there is no cross-file neighbor borrowing. Border-neighborhood effects are therefore possible. Each worker loads one original tile, with a maximum point-count guard; measured largest tile17.56M fits the20M guard. This is tile-bounded preprocessing, not a guarantee of tiny fixed memory for an arbitrarily large single tile.

## Model and data splits
pointnext_dales_s uses8 channels:crop-centered X,Y,Z; HAG; anisotropy; Nx,Ny,Nz. XYZ positions also drive geometric grouping. Centering occurs in double precision before torch float32 conversion in both training and prediction. Feature scales:[3,3,3,30,1,1,1,1]. No semantic/instance IDs, estimated ground flags, or intensity enter the model.

The target is semantic class1through8 (ground, vegetation, cars, trucks, power lines, fences, poles, buildings);0 is ignored/unlabeled. Original InsClass is retained only for provenance or future instance work. Semantic predictions do not identify individual trees or other object instances. Use generic pointnext_s with a different class mapping/schema for other taxonomies.

The3m model neighborhood is a fixed ball radius at all four downsampling stages, with32 neighbors by default. This is an explicit radius_scaling=1 deviation from the reference S preset's doubling radii. Generic pointnext_s retains radius_scaling=2 by default. Radius and neighbor cap are configurable and saved in the checkpoint.

The official11 test tiles remain separate. Validation tiles are selected only from the29 training tiles before crops are built (default6 validation,23 training). Site IDs are original tile filenames; training rejects any shared tile ID across training/validation. Training crop centers are balanced across available semantic classes by default; validation/test centers are sampled uniformly from labeled points. Class weights use actual training-crop label frequencies. Crops use with8m XY cylinder radius and4096-point budgets by default. Uniform point subsampling bounds large crops; small crops are repeated to the budget. Point IDs and site provenance remain in each block. Default64 crops per tile is a bounded training sample, not exhaustive coverage or official whole-cloud evaluation. Cropped test metrics must not be described as full DALES benchmark scores.

Run tools/dales-workflow.R after editing paths/configuration. Preprocessing outputs and crop completion markers are restartable and reject incompatible configurations. Feature stamps are embedded in dataset schemas/checkpoints. Ground/TIN/kNN features are calculated once, not per epoch. Geometric augmentation is disabled in the starter training run to keep precomputed predictors consistent.

## Measured preprocessing
All40 original tiles (492,166,718 points) were converted and feature-processed on the Windows workstation described in windows.md. The corrected version2 outputs passed count/class-histogram and HAG-range audits. Ground QA across all tiles:precision0.9576, recall0.9364. This uses semantic ground labels for evaluation only. Median processing26.54s per tile; summed per-tile elapsed1086.68s across two concurrent12-thread workers, including reading, ground classification, HAG, geometry and LAZ writing. This sum is not wall time for the concurrent run. Peak observed worker working set6208.8MiB, excluding the other worker. Per-tile measurements are in benchmarks/dales-preprocessing-results.csv. Signed HAG ranged from-6.87039 to122.34047m; negative values were retained.

The corrected training loss uses target-100 for unknown/ignored labels. R torch's1-based indexing makes ignore_index=0 unsuitable for this label convention. Analytic CPU/CUDA tests check weighted first-class loss/gradients, ignored-label zero gradients and smoothing. Historical artifacts made before this correction must not be treated as verified trained classifiers.

## Use saved runs from R
After installation/native loading described in README.md:

```r
work <- 'E:/lidar_temp/DALESObjects/dales-work'
prepared <- readRDS(file.path(work, 'crops', 'datasets.rds'))
best <- load_pointnext(file.path(work, 'model', 'best.pt'), 'cuda')
evaluate_pointnext(best, prepared$datasets$test) # sampled crops
predict_pointnext_las(best, 'FEATURE_TILE.laz', 'NEW_PREDICTION_DIR',
  tile_size=16, halo=3, point_budget=4096, overlap=.25,
  read_points=32768, memory_budget_mb=256, batch_size=2)

latest <- file.path(work, 'model', 'latest.pt')
fit <- train_pointnext(load_pointnext(latest, 'cuda'),
  prepared$datasets$train, prepared$datasets$validation,
  epochs=100, max_epochs_this_run=5, batch_size=2,
  class_weights=prepared$class_weights, augment=FALSE, seed=2026,
  checkpoint_dir=file.path(work, 'model'), resume=latest)
```

The prediction input must contain the same preprocessing feature schema. Sidecar point_id is the original record ordinal for these order-preserving DALES files. Combine it with the source/tile identifier; IDs are not globally unique across tiles. Probabilities are averaged across overlaps before selecting labels. The streamed predictor covers all points without a whole-cloud probability matrix. Its inner crops currently follow file order inside spatial tiles, whereas training crops are XY cylinders; this context-distribution difference can affect whole-cloud accuracy and must be measured separately.
