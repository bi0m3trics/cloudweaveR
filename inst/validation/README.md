# Recorded local registration audit

ABCO_54 and PIPO_18 were processed on 2026-12-15 using cloudweaveR 0.3.8,
commit `f225e1e548e907b6d49da798a0e17349cfc617d4`, Windows x64, R 4.6.0,
R torch 0.17.0 / LibTorch 2.8.0+cu128. Geometric registration used CPU C++.

Each directory contains original numerical audit exports:

- `before-after.csv`: eight accepted registration-tree edges, up to 200,000
  source queries against 500,000 reference points.
- `all-pairs-before-after.csv`: all 36 unordered scan pairs evaluated with
  composed transforms, using 100,000 source queries per pair.
- `export-record-checks.csv`: 1,000 actual uncompressed export records per scan
  checked for non-XYZ preservation and transform rounding; nine scans per cloud.

Independent point samples exclude coordinates present in fitting previews.
Fixed support means the identical source queries whose pre-registration NN
distance is <=0.5 m. Planar statistics require valid normals and planarity >=0.25
both before and after; normal neighborhoods use 0.30 m and 5–32 neighbors.
Improved/unchanged requires a non-increasing fixed median NN distance and no more
than one percentage point lost in the fraction within 0.15 m. Fewer than 1,000
fixed queries means insufficient support. These are descriptive criteria, not
statistical significance thresholds or an external accuracy standard.

Preview preparation used at most 750,000 periodic samples then 0.10 m voxels;
pair registration used 0.20 m voxels, 2 m distance, minimum held-out overlap 0.10,
and guards of 15 degrees / 5 m bounds-centre shift. Full records were transformed
in 250,000-point chunks. Source/final counts were 235,129,635 (ABCO) and
290,182,615 (PIPO). Outputs retained all points; this geometric workflow did not
apply forest semantic IVF. No original point coordinates, point clouds, models
or private file paths are distributed in these tables.

This was a separate record-streaming wrapper around the package's pair solver,
limited to the inspected LAS 1.4 format-7 layout and no EVLRs. It is not a test
of full-resolution input to the standard in-memory pair API. There was no global
pose-graph optimization, external survey control or semantic ground truth.
Version 0.3.9 does not change the geometric solver. Default-off forest IVF
semantic accuracy is a separate, unverified question.

See the source repository's `docs/registration.md` for interpretation and the
distinction between merged pair outputs and raw-record attribute preservation.

[LO-1 example execution checks](LO-1/README.md) are separate 0.3.9 results,
including full geometry registration and windowed CUDA semantic registration.
