# WUI inference execution

The development package 0.3.1.9000 adds a batched execution engine for spatial
core/context models. The published 0.3.1 Windows release uses the previous
tile-local engine. Model weights, native CUDA kernels, feature calculations,
normalization, crop geometry, crop seeds, sampled points, and vote counts are
unchanged. The ScanSect-compatible forest inference path is unchanged.

## What changed

1. Crops share a queue across tile boundaries. Full groups are combined across tiles. Legacy singleton tails remain
   singletons to preserve their numerical behavior. Each tile is committed only
   after all its predictions have been written; incomplete tiles are rebuilt
   on restart.
2. A bounded, run-local LRU caches immutable spool cells. A hash index handles
   neighboring-cell membership, and context sampling weights are computed once
   per tile. Reservoir sampling still visits the same rows in the same order
   with the same seed. Cells larger than the cache limit stream from disk.
3. One submitted GPU batch can execute while R prepares and packs the next
   batch. Results are copied back before reuse or publication. R remains on its
   main thread; there are no background R workers or additional CUDA streams.
4. Native helpers pack the final input arrays and write batch probabilities
   directly into tile contributions. This avoids intermediate feature sweeps,
   transposes, per-crop probability matrices, and result concatenations.
   Contributions are written at their original offsets, preserving vote order
   even when a singleton completes before a queued full batch.

CUDA work is normally asynchronous; copying results to the CPU synchronizes
the required work. See the [PyTorch 2.8 CUDA execution notes](https://docs.pytorch.org/docs/2.8/notes/cuda.html#asynchronous-execution).
Wall timing ends after all results have been collected and written. The
preparation, submission, and collection counters are host timings and must not
be interpreted as independent GPU kernel timings.

## Controls and memory

`batch_size` remains 2 by default. `reference_batch_size = 2L` preserves singleton
tails from the released default execution. Set it to the original batch size
when comparing a different legacy configuration. Larger batches can help GPUs with sufficient
memory; benchmark your hardware before increasing it. Model and CUDA allocator
memory are additional to `memory_budget_mb`. The spool cache uses only the
remaining estimated host-buffer budget, and records its configured limit,
peak occupancy, hits, misses, and disk bytes read. There is at most one pending
GPU result and one next batch being prepared.

```r
model <- cloudweaver_load_model("D:/models/wui_als/best.pt", device = "cuda")
cloudweaver_predict_file(
  "D:/lidar/site.laz", model,
  output = "D:/results/site-semantic.laz",
  work_dir = "D:/results/site-batched-work",
  batch_size = 8L, memory_budget_mb = 256,
  spatial_votes = 3L, max_points = 40000000,
  spatial_engine = "batched", reference_batch_size = 2L
)
```

Use `spatial_engine = "reference"` to reproduce the old tile-local execution.
The engine, batch size, and reference batch size are part of the restart configuration. Use a new work
directory when changing them. Existing 0.3.1 prediction directories require
the reference engine. Each work directory belongs to one process.

The first unrestricted implementation changed 35 of 834,565 pilot labels
near class ties. Replaying the worst crop proved that the same input produced
a probability difference of 0.004594 between singleton and nonsingleton
batches, while old and new packing at the same batch shape were identical.
The final scheduler therefore preserves legacy singleton tails instead of
accepting that regression.

Batch shape can still affect floating-point rounding on different hardware or
runtimes even with identical crop inputs. Agreement must therefore be measured on final averaged probabilities
and labels, including points near class ties. Reducing votes, changing crop
sizes, decimating points, mixed precision, and retraining are separate changes
and are not part of this optimization.

## Validation and benchmark reproduction

`tests/spatial-execution.R` checks cache eviction and oversized-file fallback,
exact context reservoirs and core slices, exact normalized input arrays, exact
contribution bytes, crop/RNG preservation, GPU reference agreement, coverage,
and recovery after an injected interruption. The existing spatial and ordinary
streaming tests also exercise the reference and nonspatial paths.

`benchmarks/wui-execution.R` accepts six positional arguments: the released
Windows installation, candidate R library, completed baseline prediction
directory, a new benchmark directory, `pilot` or `full`, and the repository
path. It reuses native CloudWeaver spool cells to isolate execution from LAS
read/write and feature computation. It does not use ScanSect inputs. Run only
one timing job at a time. Spool files are hard-linked read-only by convention;
the benchmark only creates new prediction files.

The pilot uses four contiguous 128-tile windows spread across the source. It
compares the unchanged reference engine at batch size 2 with the new engine at
batch sizes 2 and 8. The full mode checks every output point against the saved
reference contributions. Both retain three votes and record label agreement,
confidence differences, and the reference margin for any changed labels.

Prediction timing includes crop preparation, internal spool reads, packing,
inference, result transfer, and contribution writes. It excludes external
LAS/LAZ I/O, terrain/features, vote reduction, and final table/LAZ export.
Those remaining stages still contribute to end-to-end processing time.

## Measured results

Measured November 19, 2026 on Windows with an NVIDIA RTX 5080 (16 GB),
64 GB host RAM, R 4.6.0, R torch 0.17.0, and LibTorch 2.8.0+cu128.
The checkpoint and native CUDA backend are identical to release 0.3.1.
All runs use 4,096-point crops, three votes, eight CPU threads, and the
released crop/preprocessing contract. No training process was paused or changed.

| Scope | Engine / batch size | Prediction seconds | Speedup | Changed labels |
| --- | --- | ---: | ---: | ---: |
| 834,565-point pilot | Reference / 2 | 114.87 | 1.00x | 0 |
| Same pilot | Batched / 2 | 99.82 | 1.15x | 0 |
| Same pilot | Batched / 8 | 60.71 | 1.89x | 1 |
| Full 26,146,412-point scene | Saved reference / 2 | 2670.82 | 1.00x | 0 |
| Same full scene | Batched / 8 | 1964.90 | 1.36x | 2 |

Batch size 2 is the conservative file-interface default: the pilot matched
every label, confidence, and individual vote probability exactly. This is
measured agreement on this pilot, not a guarantee for every GPU or dataset.

The full batch-size-8 run had **99.99999235% label agreement**.
Its maximum winning-confidence difference was 0.00030268232,
and its mean absolute winning-confidence difference was
9.78787715e-08. The largest reference top-two class margin
among changed labels was 8.20557276e-06.
Larger batches are optional and can change labels at close class ties.

The initial numerical gate requires label agreement of at least 99.999% and
maximum confidence difference below 0.0001. The full batch-size-8 result
did not pass this gate;
the machine-readable report retains the original thresholds' outcome.
No labels or probabilities were replaced with reference outputs to improve
the agreement result.

The paired pilot ran both engines in this session. The full comparison uses
the earlier completed 0.3.1 reference run, so its timing ratio can also reflect
system load and filesystem caching between runs. It is a prediction-phase
comparison, not a measured end-to-end speedup. Feature computation, final
vote reduction, and LAS/LAZ export were not rerun or timed here.

Reports: [pilot](../benchmarks/reports/wui-pilot-0.3.1.9000.json) and
[full scene](../benchmarks/reports/wui-full-0.3.1.9000.json).
The source scene is the Coconino WUI example in
[model examples](model-examples.md), which records source and model hashes.
The existing README figure and exported LAZ retain their original 0.3.1
predictions, so their provenance remains valid.

## Installing the Windows development binary

These execution changes are in development version **0.3.1.9000**, not the
published 0.3.1 deployment assets. The development binary reuses the tested
0.3.1 dependencies, models, and torch runtime. Its bundled CUDA backend is
unchanged; its R package DLL contains the new cache, packing, and output helpers.

After installing the complete 0.3.1 Windows deployment, close any R sessions
using CloudWeaver. In a fresh R session, install the development ZIP into that
deployment's private library:

```r
installation <- file.path(Sys.getenv("LOCALAPPDATA"), "cloudweaverR", "0.3.1")
install.packages(
  "D:/downloads/cloudweaverR_0.3.1.9000.zip",
  repos = NULL, type = "win.binary",
  lib = file.path(installation, "library")
)
source(file.path(installation, "activate.R"))
stopifnot(as.character(packageVersion("cloudweaverR")) == "0.3.1.9000")
```

Use the same R 4.6.x Windows runtime as the deployment. Installing only into
your ordinary user library will not replace the package selected by the
deployment's activation script. Start prediction in a new work directory.
Keep the released 0.3.1 binary available if you need to restore the original
package; the original models and torch runtime do not need replacement.

