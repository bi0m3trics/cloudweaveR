# Preprocessing, IVF and coverage

This describes the 0.3.9 source. Weights are unchanged; IVF now defaults to off.
The checkpoint's saved schema governs feature names, units and sampling.

## IVF is optional and off by default

IVF means **isolated-voxel filtering**, not an inverted-file nearest-neighbor index.
Raw forest inference and inventory accept `ivf=FALSE` (default), which retains
isolated returns. Set `ivf=TRUE` to apply native `pn_ivf_keep` before terrain
estimation, restoring the previous release's behavior. Its filter settings are
`resolution = 0.01` m and `max_neighbors = 1L`. For each
point, the operation counts all points in the query voxel and its 26 adjacent
cells, including the query itself. Counts <=1 are removed. Duplicates count
separately. This is a cell-neighborhood rule, not a 1 cm Euclidean radius test,
and it does not retain only one point per occupied cell.

```r
segment_lidar("plot.laz", forest, output="all-points.laz") # IVF off
segment_lidar("plot.laz", forest, output="filtered.laz", ivf=TRUE)
cloudweaver_segment(las, model, ivf=FALSE)
cloudweaver_inventory_file("plot.laz", forest, "inventory", ivf=FALSE)
```

`segment_lidar()` and `cloudweaver_predict()` forward this named option to
`cloudweaver_segment()`. The filter's resolution/count threshold remain fixed by
the released forest contract; there is no public filter-size override. The
low-level helper `cloudweaver_isolated_voxel_filter()` is internal. Existing
checkpoint metadata continues to describe training-time IVF; an inference flag
does not rewrite it or retrain the weights. New raw preparation defaults off;
importing existing training cells does not regenerate their preprocessing.
WUI XYZ inference and geometric pair registration do not call forest IVF;
`ivf=TRUE` is rejected for unsupported model paths rather than silently ignored.
Already classified LAS inventory does not rerun raw neural preprocessing.

Changing IVF changes terrain candidates, grid origin, geometry support and
possibly predictions on points that remain. No claim of equal semantic accuracy
is made for default-off inference. Use `ivf=TRUE, ground_method="csf"` for the
previous training-time preprocessing choices, with the appropriate model/crop
contract. Compare both options on held-out labeled scans before choosing for a
new deployment. This release changes neither learned weights nor class order.

See [R/forest-ground.R](../R/forest-ground.R), [R/voxel.R](../R/voxel.R),
[R/forest-workflow.R](../R/forest-workflow.R), and the 27-cell/duplicate regression
in [test-forest-ground.R](../tests/testthat/test-forest-ground.R).

## Four different neighborhood settings

| Stage | Released forest setting | Effect |
|---|---|---|
| Optional IVF | Off; when enabled, 0.01 m cells, 27-cell count, threshold 1 | Removes isolated source returns only when requested |
| Model representatives | First point per 0.04 m X/Y/HAG cell | Reduces model input; retained full-resolution points inherit their cell's probabilities |
| Covariance features | 0.10 m radius on representatives | Computes verticality, linearity and anisotropy |
| Encoder ball queries | 0.10, 0.20, 0.40, 0.80 m, max 32 neighbors | Defines neural aggregation at each stage |

The `ivf` flag controls outlier filtering; `voxel_size` controls model
representatives where the selected checkpoint path permits it. Changing any of
these settings is a preprocessing/model change, not a promise of density
invariance. Physical radii and representative sampling reduce some density
effects; sparse support, occlusion and sensor characteristics still matter.

## Terrain and HAG

PTD is the current raw forest inference default via
`lidR::ptd(res=10, angle=30, distance=2, spacing=.25)`. Select
`ground_method="csf"` for the checkpoint's training-time parameters:
`sloop_smooth=FALSE`, `class_threshold=.2`, `cloth_resolution=.1`, `rigidness=1`,
`iterations=500`, `time_step=.65`. CSF needs RCSF. Generic scratch model metadata
still records CSF; it must not be confused with the newer inference default.

Raw forest preprocessing selects low ground candidates on an initial 0.05 m XY
grid, with a bounded grid-cell budget; effective spacing can increase to meet it.
LAS classifications 7 and 18 are excluded from terrain candidates. Ground vertices
are thinned at 0.10 m, triangulated through `geometry::delaunayn()`, and queried
by native interpolation. Outside the TIN, the nearest ground vertex supplies
terrain elevation. HAG is `max(Z - terrain, 0)`, stored at float32 precision.
This path computes HAG natively; it does not call `lidR::height_above_ground()`.

For the released forest model, neural coordinates are localized X/Y/**HAG**, not
physical Z. A separate uncentered HAG feature is retained. The released WUI model
uses centered physical XYZ divided by 3, with no HAG/intensity predictor. Its
exported HAG field is separate from those three model channels.

## Coverage, attributes and memory

With IVF off, the forest path retains input points, including isolated returns.
With IVF on, representative mapping covers every **retained** point but does not
assign labels back to removed isolated returns. Original order is
retained within that subset. The source file itself is untouched. Record input,
retained and representative counts from `preprocessing.rds` and
`cloudweaver-voxel-complete.rds`; representative count is not output count.

Compact forest exports have four extra dimensions (`pred_label`, `pred_conf`,
`hag`, `foliage_prob`), or five with inventory `treeID`. WUI has three
(`pred_label`, `pred_conf`, `hag`). Other input extra dimensions are omitted.
Standard LAS fields are retained for selected points, but terrain preparation
can update `Classification` for ground; it is not a bitwise-preservation promise.
Converter-supported
fields bound what can be preserved from non-LAS input formats.

`memory_budget_mb` controls streamed prediction buffers, not total process memory.
Forest input and prepared LAS data still reside in host memory; `max_points`
defaults to 20 million per segmentation call (raw inventory permits 120 million
unless overridden). These are count guards, not host-memory guarantees.
`cache_prepared=FALSE` avoids writing the optional
full prepared RDS but does not make preprocessing fully disk-backed. Partition
larger scans spatially with context; keep original row IDs in an external manifest
if results must be joined to a larger source. Use separate work directories for
different inputs, models, ground methods or geometry settings. Incompatible cache
metadata is rejected. The effective `ivf` flag is saved in `cloudweaver-voxel-config.rds`,
`preprocessing.rds` and raw inventory manifests. Changing it invalidates the work
directory. Older forest work directories are rejected even with `ivf=TRUE`;
start a fresh directory instead of mixing old filtered and new unfiltered caches.
