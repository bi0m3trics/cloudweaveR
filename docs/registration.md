# Scan registration and large-scan validation

For runnable four-scan geometry and semantic examples, start with
[examples/README.md](../examples/README.md). The supplied `LO-1-scans.zip` uses C
as reference and stations 1/2/3 as moving scans. That example assembles each scan
once, separately from the package's merged pair files. Both pathways accept a
common XY window for faster comparisons; full files remain the default.

`register_tls_scans()` fits a moving scan to a fixed reference using geometry.
It uses R and CPU C++ point operations; no trained model or Python is needed.
Both inputs are loaded into host memory. Use meters and compatible coordinate
systems, and choose new output names.

```r
library(cloudweaveR)
fit <- register_tls_scans("reference.laz", "moving.laz",
  output="pair_registered.laz", max_distance=2, voxel_size=.2, min_overlap=.1)
fit$report
```

The package estimates a vertical-structure global seed, performs robust
point-to-plane refinement and checks held-out nearest-neighbor overlap at
0.15 m. Ambiguous structure or insufficient support is rejected. Public defaults
are `max_distance=10`, `voxel_size=.2`, `min_overlap=.05`; the local large-scan
audits below deliberately used the stricter settings in the example. Registration
quality still needs inspection; a passing overlap threshold is not survey accuracy.

## Output and transform contract

The LAS/LAZ output contains **both** the fixed reference and transformed moving
points. `PointSourceID` is replaced with 1 for reference and 2 for moving points.
Only the implemented shared standard-field subset and shared semantic fields
are retained. Arbitrary extra dimensions such as `Original cloud index` are not
preserved by this pair output. Coordinates may be quantized by the constructed
LAS header. The output is not a lossless moving-scan-only export.

The JSON report contains `source_files`, `anchor_index`, `scans` and `diagnostics`.
The second scan's 4×4 transform maps original moving coordinates into original
reference coordinates, using homogeneous column-vector convention:

```r
report <- jsonlite::read_json(fit$report, simplifyVector=FALSE)
T <- do.call(rbind, lapply(report$scans[[2]]$transform, unlist))
# xyz is an N-by-3 matrix of moving coordinates:
# moved <- sweep(xyz %*% t(T[1:3,1:3]), 2, T[1:3,4], "+")
```

Composition for a pair fitted in its parent's original frame is
`global_moving = global_parent %*% pair_transform`. Do not apply transforms to the
already merged pair output and then treat it as an original scan. Inspect
`diagnostics$held_out$overlap` and `$rmse`; the latter is RMSE only for neighbors
within the diagnostic radius, not an overall cloud registration error.

## Semantic registration

```r
register_tls_scans_semantic("reference.laz", "moving.laz", model=forest,
  output="semantic_pair.laz", device="cuda", ivf=FALSE)
```

CUDA is used for neural classification when selected; geometric fitting remains
CPU work. Omit `model` only when both inputs already contain valid seven-class
forest `pred_label` and `hag`. This is not a WUI-model registration method.
Shared semantic fields can be exported for both scans; unpredicted rows use
class 255 / floating sentinel -9999. The `python` argument is unused compatibility
syntax. New raw semantic prediction defaults to IVF off; `ivf=TRUE` restores the
earlier filter choice. See [preprocessing](preprocessing.md).

## Merged multi-scan clouds with hundreds of millions of points

The exported registration functions do not split a merged cloud automatically,
provide a pose graph, or promise bounded host memory for whole merged inputs.
The December 2026 local audit used a separate record-streaming wrapper:

1. Split records by `Original cloud index`, preserving bytes and scan IDs.
2. Fit pairs on previews of at most 750,000 periodically sampled returns followed
   by 0.10 m voxel filtering. Use 0.20 m registration voxels, 2 m distance,
   10% held-out overlap and correction guards of 15 degrees / 5 m centre shift.
3. Select another connected parent for rejected pairs and compose accepted
   transforms into an overlap tree. No global loop-closure adjustment was used.
4. Apply only XYZ changes to original records in 250,000-point chunks, preserving
   all non-XYZ bytes, and compress a final full-resolution LAZ.
5. Check output count/schema, sampled actual records and independent before/after
   geometry. Fixed point order is scan-group order, with original within-scan order.

That wrapper was deliberately limited to LAS 1.4 format 7, the first unscaled
float32 scan-index extra dimension, and no EVLRs. It is not an exported/general
format guarantee of cloudweaveR. Its raw-record preservation result must not be
attributed to the standard merged pair writer above. The local wrapper remains
a separate work artifact; this repository includes its numerical audit tables,
not the original scans or a general streaming registration API.

## Measured results, 2026-12-15

These used cloudweaveR 0.3.8 at commit
`f225e1e548e907b6d49da798a0e17349cfc617d4`, Windows x64, R 4.6.0,
R torch 0.17.0 and LibTorch 2.8.0+cu128. Registration code is unchanged in 0.3.9;
these are historical measurements, not fresh 0.3.9 benchmarks or semantic scores.

| Cloud | Scans | Full-resolution points | All-pairs improved/unchanged | Mixed/worse | Insufficient support |
|---|---:|---:|---:|---:|---:|
| ABCO_54 | 9 | 235,129,635 | 31 / 36 | 4 | 1 |
| PIPO_18 | 9 | 290,182,615 | 35 / 36 | 1 | 0 |

Every accepted tree edge improved its median NN/overlap check in both runs.
PIPO pair corrections were only 0.009–0.048 m and 0.011–0.051 degrees: the scans
were already closely aligned. The mixed PIPO pair increased median NN distance
by 0.424 mm and median plane residual by 0.907 mm. ABCO had larger corrections
and some weak-overlap pair checks worsened despite improved tree-edge medians.

The audits used 500,000 original returns per scan after excluding every
preview-coincident coordinate. Tree edges used 200,000 queries; all pairs used
100,000. Median/p90 NN checks use the identical queries whose original NN
distance was <=0.5 m. Plane checks require valid normals and planarity >=0.25
before and after (0.30 m radius, 5–32 neighbors). The classification rule requires
a non-increasing median NN and no more than a one-percentage-point reduction in
the fraction within 0.15 m. Fewer than 1,000 fixed queries means insufficient support.

Each export retained its complete input count. Checks on 9,000 actual output
records per cloud confirmed exact non-XYZ bytes, scan IDs and transform rounding
<=0.000125 m per axis on the 0.00025 m grid. This samples the uncompressed output;
it is not a complete checksum of the compressed export. Viewpoint, sampling,
occlusion and missing CRS limit interpretation. No external survey control,
stem-diameter accuracy or global loop-closure accuracy was established.

Tables and sampling metadata: [validation archive](../inst/validation/README.md).
