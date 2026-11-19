# Optional density reduction and full-cloud mapping

```r
library(cloudweaverR)
library(lidR)
model <- cloudweaver_load_model("model/best.pt", device = "cuda")
las <- readLAS("site.laz")
segmented <- cloudweaver_segment(
  las, model, voxel_size = 0.14, voxel_features = "full",
  work_dir = "site-voxel-014", output = "site_segmented.laz"
)
```

The 23 DALES training tiles average 49.9051 points/m², equivalent to 0.1416 m
horizontal spacing. This is not measured nearest-neighbor spacing. A 0.14 m
**3D** grid limits redundant local samples but does not guarantee 50 points/m²:
vertical structures can occupy many voxels above the same horizontal cell.
It cannot increase sparse-cloud density.

Grid cells use `floor((XYZ - voxel_origin) / voxel_size)` in double precision,
before model coordinate centering. Default origin is fixed at (0,0,0), so tile
boundaries do not shift the grid. Each occupied cell retains the actual point
nearest its center; exact ties retain the earliest original row. Representatives
are returned in original row order. No coordinates or intensity values are averaged.
The native hash sampler uses expected linear time and O(N + occupied voxels)
host memory; it constructs no pairwise distance matrix. It runs on CPU; model
prediction can run on CUDA. One LAS object, mapping vectors and feature
preprocessing remain in host memory, subject to `max_points`; this is not an
out-of-core voxel preprocessing API.

Representatives use the checkpoint's saved crop geometry and point budget.
Class probabilities are averaged across overlapping predictions before labels
and confidence are mapped to every original point **in the same voxel**.
No nearest-neighbor propagation crosses voxel boundaries or empty space.
The maximum representative distance is recorded in `voxel-complete.rds` and
is bounded by sqrt(3) times voxel width. Original coordinates, standard LAS attributes and order are retained. Working
R objects can retain additional source attributes; public extra fields follow
the compact schema below. The general predictor returns:

| Field | Meaning |
|---|---|
| pred_label | Semantic class code from checkpoint mapping |
| pred_conf | Representative's averaged maximum class probability |

The R result retains internal `pred_direct` (1 for a representative) and
`pred_rep_id` (representative's one-based original row). Since 0.3.1 these are
omitted from LAS/LAZ exports; sampling provenance remains in the restart sidecars.

All eligible input points receive a label. Inherited confidence describes the
representative, not independent evidence for each original point. Mixed-class
voxels, thin objects and class boundaries can lose information. Voxel sampling
changes network neighborhoods and fixed-count crop construction. The current
100-epoch checkpoint was trained on raw points, so improved accuracy is **not
assumed** and voxel sampling remains disabled by default.

`voxel_features="full"` retains the existing checkpoint's full-density k=20
geometric-feature convention, selecting those features at representatives.
`"voxel"` recomputes ground, HAG and k=20 geometry after sampling and changes
the feature distribution too. Training and inference should use the same
choice in a future voxel-trained model. This release does not retrain the
existing model automatically. Clouds retaining fewer than 256 representatives
are rejected rather than silently upsampled. Restart metadata checks original
cloud content, checkpoint, grid, feature mode and preprocessing versions.

`cloudweaver_voxel_sample(xyz, .14)` exposes `representative`, `map`, `counts`
and `max_distance` for preparing consistently sampled training data. `map`
indexes the representative array; `representative[map]` gives original row IDs.
Do not voxelize across train/validation site boundaries or transfer labels
by majority vote across those splits.

## Voxel-trained checkpoint contracts (version 0.1.2)

A model carrying `config$voxel_contract` automatically enables its saved voxel
width, global origin and feature policy through the public LAS API. Explicit
conflicting arguments are rejected. The contract records version, size, origin,
features, representative selection and tie behavior, and survives native R
checkpoint save/load. Raw-trained checkpoints retain the optional behavior above.
The low-level feature-LAS predictor expects already sampled/prepared input and
does not perform this preprocessing itself.

`tools/dales-voxel-30.R` implements a separate 30-epoch DALES adaptation run at
0.20 m, initialized from the completed raw-cloud best checkpoint with a fresh
AdamW optimizer and LR 0.001. Ground/HAG/k20 features are recomputed after voxel
sampling for every training, validation and target cloud. Three new crop banks
use the same 23/6 site split and saved 3 m network/8 m crop geometry. Sequential
voxel PointID values are used for crop indexing; SourcePointID retains original
row ordinals. Target predictions map to the original LAS records before export
and roundtrip auditing. See that run's REPORT.md for measured outcomes once done;
this description does not claim training completion or accuracy improvement.

## Public output fields (0.3.1)

Working R objects may retain source attributes and internal predictors. Public
LAS/LAZ exports retain standard LAS fields and only `pred_label`, `pred_conf`,
`hag`, `foliage_prob` (forest only), and `treeID` (inventory only). Other extra
attributes are omitted. Raw input files remain untouched.
