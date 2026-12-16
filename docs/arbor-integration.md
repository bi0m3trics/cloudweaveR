# TLS/MLS tree inventory

cloudweaveR supplies semantic labels, HAG and semantic probabilities. Unmodified
Arbor supplies seed detection, woody instances and QSM reconstruction. A maintained
cloudweaveR R adapter uses Arbor's native Orbicular fitter for measured DBH.
The main deliverables are an attributed LAS/LAZ and a CSV of tree attributes.

```r
source("examples/lo1-common.R") # source checkout root
inputs <- lo1_inputs()
p <- cloudweaveR::cloudweaver_arbor_parameters()
p$qsm$ransac_tolerance <- 0.01 # DBH adapter tolerance cap, meters
p$qsm$min_measurable_dbh <- 0.01
p$qsm$min_measurable_radius <- 0.005
result <- cloudweaveR::cloudweaver_inventory_file(inputs[["C"]], lo1_forest_model(),
  "results/LO-1/inventory-custom", plot_center=NULL, plot_radius=11.28, buffer=10,
  edge_buffer=1, min_dbh=0.01, arbor_params=p)
```

For a whole available crop, use `plot_center=NULL`, as above. For a field plot,
set its surveyed center in the scan's coordinate system. LO-03 uses a 1 m scan-edge
exclusion. The 11.28 m circular radius covers approximately 399.73 square meters.
Edge distance is measured inward from the convex hull of the available points;
it does not detect internal scan gaps or ensure complete crowns.

## Pipeline and returned instances

1. cloudweaveR computes raw-file semantics and HAG with the checkpoint's native
   preprocessing. IVF is off by default in 0.3.9; `ivf=TRUE` removes isolated raw
   returns. Output order and counts match the retained semantic cloud.
2. A compact Arbor working cloud contains only learned trunk (2) and branch (3)
   points plus ground support sampled from `Z - hag`. Debris is excluded.
3. The stock-Arbor R adapter obtains native passage counts, restores the learned
   wood mask, finds seeds and runs woody instance segmentation. Native progress
   messages and bars remain enabled. See [compatibility](arbor-compatibility.md).
4. Fixed woody IDs transfer to foliage within `foliage_distance` (default 0.5 m).
   `foliage_method="connected"` fills remaining connected foliage through a graph
   with `foliage_voxel=0.1`, `foliage_gap=0.2`, and `foliage_max_path=5`, all in
   meters. Existing woody and directly attached foliage IDs are never reassigned.
   Competing IDs follow the shortest permitted path. Disconnected foliage stays
   0. `foliage_method="nearest"` reproduces the former direct-only behavior.
5. Arbor reconstructs woody QSMs. cloudweaveR fits measured DBH to trunk points
   at 1.37 m along the native stem from its ground root. This differs from a
   horizontal 1.37 m slice on a leaning tree. Native QSM volume remains native.
6. Height uses the highest assigned wood/foliage point minus root Z. Crown base
   uses the lowest attached foliage point minus root Z, with no percentile.
   This is a geometric crown-base proxy; semantic foliage does not establish
   whether foliage is alive.

**The exported `treeID` is the combined wood-and-foliage instance.** Arbor's
wood-only instance is used internally for reconstruction. Ground, low vegetation,
debris, miscellaneous points and unattached foliage remain `treeID=0`. Crown
connectivity improves coverage, but touching crowns can still have ambiguous
boundaries. Larger gap/path settings increase the risk of cross-tree attachment.

## Semantic fields: source and meaning

| Extra field | Source and meaning |
|---|---|
| `pred_label` | cloudweaveR's winning semantic class |
| `pred_conf` | cloudweaveR's averaged probability of the winning class |
| `hag` | Native cloudweaveR height above ground, meters |
| `foliage_prob` | cloudweaveR's averaged probability specifically for forest class 4, foliage |
| `treeID` | Arbor woody ID extended to connected foliage by cloudweaveR; 0 unassigned |

`foliage_prob` is **not Arbor's wood/foliage likelihood** and **not confidence in
the instance assignment**. The current forest checkpoint uses migrated cloudweaveR
2,000-epoch seed-43 weights. Crop votes are averaged on representative points and
mapped back within their voxels. `pred_conf` and `foliage_prob` can differ: the
winning class may not be foliage. Neither score is field-calibrated confidence.

Only these five extra attributes are written for inventory. Semantic-only forest
outputs omit treeID. Standard LAS attributes (coordinates, intensity, RGB,
Classification, etc.) remain. Other extra attributes, intermediate predictors,
`pred_direct`, `pred_rep_id`, and the old `pred_confidence` name are not exported.
Original input files are untouched. The R result can retain working attributes.
Stock rlas reads this compact schema; HAG does not need to be dropped.

The raw-file entry point accepts `ivf=FALSE` (default) or `ivf=TRUE`. Changing it
requires a fresh semantic work directory. `cloudweaver_inventory_las()` consumes
an already classified LAS and does not reapply the raw inference filter. See
[preprocessing](preprocessing.md) for the training/inference difference and
[references](references.md) for Arbor attribution.

WUI ALS produces `pred_label`, `pred_conf`, and `hag`. Its vegetation class does
not distinguish foliage from wood, so it does not invent a `foliage_prob` field.

## Attributes, quality and sidecars

- `trees.csv`: accepted measurable trees, including DBH source/support and volume
  status. Distances are meters, volume is cubic meters.
- `trees-audit.csv`: every detected instance, exclusions and native QSM messages.
  A failed QSM does not erase a separately measured DBH. Flagged native volume
  is missing in `volume_m3`; its untrusted value remains in `qsm_volume_m3` for audit.
- `point-diagnostics.rds`: row-aligned `tree_included`, `arbor_status`, and
  `foliage_link_m`, outside LAS extra bytes.
- `forest-qsf.rds`, optional cylinder CSV, seeds and native logs: reconstruction
  diagnostics. QSMs are an internal measurement step, not the main deliverable.
- `parameters.json`/RDS, `inventory.rds`, `timings.csv`: effective settings,
  provenance and stage wall times. These timings include I/O where stated.

`foliage_link_m` is distance in meters along the attachment path back to assigned
wood: direct distance for initial anchors, graph path plus endpoint offsets for
newly attached foliage. -1 means non-foliage or unassigned. It is not confidence,
a crown radius, or a measured branch length.

The minimum inventory DBH defaults to 1 cm and height to 2 m. Valid small stems
remain eligible. Outside-plot and scan-edge trees remain in the instance cloud
and audit but are excluded from the accepted CSV. Volume can be missing on an
otherwise measurable tree. Allometry-only diameter estimates are not accepted
as measured DBH. Field accuracy has not been established by the integration tests.
