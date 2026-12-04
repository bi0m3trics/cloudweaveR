# Model and runtime comparisons

Accuracy, preprocessing, end-to-end prediction, and model-only inference are
reported separately. Combining them into one elapsed time would obscure whether
a change came from LAS I/O, feature construction, crop sampling, or the network
runtime.

## Required comparisons

1. **Accuracy:** evaluate each checkpoint on a frozen held-out set compatible
   with its feature contract. Record the exact checkpoint epoch, test sites,
   crop policy, and number of scored point appearances. Scores from different
   held-out policies are labeled non-paired and are not treated as direct
   improvements.
2. **Model-only runtime:** launch each runtime in a fresh process, create the
   same CUDA tensor shape, warm up, and time the same number of forward passes.
   Report precision because the legacy ScanSect/OpenPoints evaluation uses CUDA
   float16 autocast while cloudweaverR currently uses float32.
3. **Fixed-crop native runtime:** use
   `cloudweaver_benchmark_checkpoint()` on saved real crops. It records load
   time, inference throughput, sampled process RSS, CUDA peak allocation, and
   metrics in a fresh R process.
4. **Preprocessing/end-to-end:** use the same source file on the same local
   volume, record cache state, and report wall time and process working set.
   Network-share and local-disk runs are separate scenarios.

`tools/benchmark-openpoints-runtime.py` and
`tools/benchmark-native-runtime.R` implement the matched model-only workload.
The OpenPoints result describes the older Python path; the R result describes
LibTorch plus cloudweaverR's C++/CUDA point operations. Run each command alone
so concurrent GPU training or another benchmark cannot contaminate its timing
or peak-memory measurements. Repeat the pair at least three times for a formal
performance claim; a single pass is a qualification measurement only.

The frozen forest baseline is the ScanSect 2,000-epoch OpenPoints checkpoint.
The initial native forest qualification run is 100 epochs, so accuracy changes
also reflect training duration and cannot be attributed solely to the runtime
port. The existing DALES raw9, voxel9, and shape12 checkpoints are retained as
historical baselines. The new eigen13 model uses a different feature contract;
its comparison establishes system-level performance, not an isolated C++
effect.

## Exact forest crop selection

Forest inference requests 16,384 neighbors per crop. The original nanoflann
sorted-array collector moved up to k entries for every accepted candidate.
The native forest index now uses a bounded max-heap for k >= 64, followed by
one final sort. Small queries, including the prediction-center grid's k = 1
queries, retain the original collector.

The heap retains the original traversal order for equal-distance neighbors.
Point order matters to sampling, float32 centering and model inference, so
matching the neighbor set alone is insufficient. Regression fixtures capture
the original ordered IDs for lattice ties, duplicate points, off-cloud queries,
the collector threshold and requests larger than the cloud. This change does
not alter the preprocessing recipe, crop geometry, checkpoint, inference
precision, or probability voting.

For a prediction-only comparison, reuse the same native preprocessing in a
new work directory and recompute every crop and vote. Record that cache reuse
explicitly; do not report it as a fresh raw-file preprocessing benchmark.
Compare labels, HAG, foliage probabilities and prediction confidence against
the previous native output, and compare labels against the frozen ScanSect
reference. Never reuse prediction caches in this benchmark.

### June MLS qualification measurement (2026-11-18)

Using the original ScanSect 2,000-epoch seed-43 weights on
2021-06-06_12-20-20_MLS_Clip_GeoRef.laz, batch size 8 and 16,384 points per crop:

| Prediction phase | Seconds |
|---|---:|
| Previous native collector | 1436.31 |
| Exact heap collector | 903.50 |
| ScanSect reference | 178.67 |

This single full-scene measurement is a 1.59x native speedup (37.10% less
prediction time). It excludes file I/O, model loading, preprocessing and
geometry. The new run reused only previously validated native preprocessing;
every crop and vote was recomputed. Both the previous isolated reference and
the new full run had no concurrent DALES training. DALES finished its configured
1,000 epochs naturally before the new run; it was not paused for this change.

All 23,401,089 output labels were identical to the previous native run. HAG,
foliage probability and prediction confidence were also exactly identical.
Agreement with ScanSect remained 99.9737833% (6,135 differing points). This is
agreement between predictions, not a ground-truth accuracy measurement.

The optimized native prediction remains 5.06x slower than this ScanSect
reference. Float32 inference is retained, whereas ScanSect uses CUDA float16
autocast; the remaining model/runtime costs are not resolved by the collector
change. Do not present the cache-assisted total wall time as a fresh raw-file
end-to-end speedup.

## Forest FP32 batch packing on BLK360

A Windows RTX 5080 processed all 37,776,812 input points with the forest
PointNeXt-S checkpoint, 16,384 points per crop and 18,218 grid crops.
Each full run used fresh semantic work files, disabled the isolated-voxel
filter for full coverage, grouped tree instances, and wrote LAS in source order.
The wall times include the source-order export and exclude independent validation.

| Implementation | Batch | Crop prediction | End to end |
|---|---:|---:|---:|
| Original R packing | 8 | 745.2 s | 922.2 s |
| Native packing prototype | 16 | 425.2 s | 616.3 s |
| Integrated package | 16 | 505.0 s | 713.4 s |

The package and prototype produced the same 473 tree IDs, semantic labels,
winning-class confidences and foliage probabilities on every point. XYZ, RGB,
intensity and record order matched the source scan. A subsequent paired replay
of 1,024 fixed crops took 32.6 and 31.9 s in the package and 31.6 and 30.3 s in
the prototype. The full-scan times are individual observations.
