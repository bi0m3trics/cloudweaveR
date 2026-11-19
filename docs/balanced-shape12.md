# Full-resolution, density-balanced shape experiment

All source points and original IDs are retained for feature generation and final
prediction. The native CPU feature operation uses a centered 1 x 1 x 1 m box
by default; dimensions are configurable through pointnext_shape_schema().
This is a physical volume, not k nearest neighbors or a one-meter radius.

Within each box, points are grouped by fixed-origin 0.20 m weighting cells.
Each point receives weight 1/(its cell's point count inside this query box).
The cell's total contribution is therefore one, even at partial boundary cells.
A double-precision weighted mean and covariance yield descending eigenvalues
lambda1 >= lambda2 >= lambda3 and the least-variance normal. Shapes are:

* Linearity: (lambda1-lambda2)/lambda1
* Planarity: (lambda2-lambda3)/lambda1
* Sphericity: lambda3/lambda1
* Anisotropy: (lambda1-lambda3)/lambda1

Anisotropy = linearity + planarity = 1 - sphericity for valid neighborhoods.
The requested twelve channels contain correlated signals, not twelve independent
sources of information. Order is X, Y, Z, HAG, anisotropy, Nx, Ny, Nz,
RawIntensity, linearity, planarity, sphericity. Original scales remain unchanged;
new ratios have unit scale. HAG uses the saved full-resolution CSF/terrain recipe.

At least three points in three occupied cells and nonzero leading variance are
required. Unreliable shape features are zero with GeometryValid=0; nonunique
normals are zero with NormalValid=0. These flags and GeomCells are auxiliary
LAS fields, outside the twelve predictors. No source geometry is decimated.

The KD-tree query uses a bounding sphere followed by an exact inclusive box
test. Per-worker cell counters are reused; there is no N-by-N distance matrix.
Coordinates are query-relative doubles. Memory includes the source/query and
feature matrices, KD-tree, point-to-cell IDs, and one integer counter per occupied
cell per feature thread. Large object preprocessing still uses host memory and
the 20-million-point guard; this is not an out-of-core feature engine.

Network geometry remains PointNeXt-S with 3 m ball groups and a cap of 32
neighbors. Core/context geometry remains 8 m / 8 m, 4096 total input points and
at most 2048 core targets. Context sampling uses inverse cell-population weights
with the same 0.20 m grid in training and prediction. The bounded context
candidate reservoir is still uniform; these changes do not make the architecture
mathematically density invariant.

Training-only density augmentation retains a random 35-100% of crop rows,
then fills the tensor budget with retained rows. Repeated padding has no new
supervised contribution. This temporarily changes network input density without
decimating source files or final prediction targets. Cached shape/HAG features
are retained during augmentation; they are not recomputed online on each thinned
crop. This limitation is separate from the explicitly recomputed geometry
stability tests at fixed query locations.

The ten-epoch experiment initializes compatible weights from the raw-model
epoch-81 checkpoint. The stem expands from nine to twelve channels; new weights
are zero, compatible existing weights are copied. A fresh AdamW optimizer uses
LR 0.001 with a ten-epoch cosine schedule. Three new crop banks and the same
23/6 spatial split are used. Best checkpoint selection uses validation mean IoU;
the target test cloud is scored after selection. Geometry, context sampling,
augmentation and extra training all change, so the result is not a per-predictor
importance study or a controlled geometry-only ablation.

Tests cover an independent R reference, projected coordinates, exact boundaries,
lines, planes, isotropy, degeneracy, whole-cell oversampling and thinning. Equal
replication within each occupied cell cancels algebraically in the weights.
Arbitrary thinning changes occupied support and within-cell coordinates; missing
geometry cannot be recovered. Measure class F1 under density changes rather than
claiming density invariance from feature definitions alone.

Reproduction: tools/dales-shape12-10.R. Workspace run directory:
dales-work/shape12-balanced-10-v1. The run's completion report contains measured
accuracy and limitations; this document does not imply completion of a running job.
