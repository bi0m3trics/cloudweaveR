> Provenance: this document describes the predecessor pointnextR core and its recorded runs. cloudweaverR reuses that implementation; see package-validation.md for tests of the independent package and LAS interface.

# Validation status
This is an implemented research package, **not production-ready**. All results refer only to the explicitly recorded Windows workstation and installed stack in windows.md. The DALES workflow and its separate data audit/results are documented in dales.md and the working dataset's REPORT.md. Original DALES PLY files remain unchanged.

Final R CMD check --no-manual --no-vignettes --no-build-vignettes: **Status: OK**, including metrics, model, operations, stream and training tests with the native CUDA backend configured. Separate CPU-only native DLL build/proof and documented R Windows build helper also passed. The CPU-only build was tested against this installed LibTorch cu128 distribution; a machine with CPU-only LibTorch has not been tested.

Host CPU: Intel(R) Core(TM) i7-14700F; 28 logical processors; 63.8 GiB physical RAM. Windows peak working-set reporting includes this process only.

Version0.0.2 final Windows/CUDA check also passed DALES geometry/provenance, coordinate-feature/save-load and analytic ignored-label/weighted-loss tests. The fresh-model CPU/CUDA maximum absolute logit difference was1.855195e-6. Tiny overfit reached100% accuracy, loss0.8977209 to0.003187784 in80 steps. These fixture results do not establish official reference-weight parity or DALES accuracy.

## Implemented and tested locally
- Rtools R package installation and MSVC/NVCC native DLL build; R torch CUDA allocation on RTX 5080.
- Borrowed CUDA tensors cross the official Lantern handle interface without staging point data on the CPU. Differentiable custom scale operation passes CPU/CUDA forward/backward checks, including an explicit nondefault CUDA stream.
- FPS, strict ball queries, nearest-neighbor indices, gather/group and inverse-distance interpolation: CPU/CUDA agreement, prefix padding, empty support, coincident points, radius boundary behavior, deterministic constructed index cases, repeated-index backward and a finite-difference grouping gradient check.
- Faithful-width PointNeXt-S forward/backward with finite parameter gradients. Full-model CPU/CUDA comparison uses identical fresh states with rtol1e-3/atol1e-4, before fitting tiny-batch batch normalization. Post-fit backend comparisons proved sensitive to the ill-conditioned tiny fixture and are not a numerical parity guarantee. Tiny fixed two-class synthetic overfit requires >95% accuracy after 80 steps (seed13, 2x256 points, xyz features, AdamW .01). These are smoke tests, not acquisition-level semantic accuracy.
- Native save/load prediction equivalence, optimizer/scheduler/RNG resume, metric formulas, and rejection of train/validation site overlap. Batched training requires equal-sized crops.
- Batched tiled CUDA prediction, direct coverage of every point, independently checked probability averaging, config mismatch rejection and restart reuse. Synthetic LAS and LAZ round trips passed with rlas 1.9.5.

## Measured complete prediction results
| Input | Points | Seconds | Points/s | Peak host MiB | Peak GPU allocated MiB |
|---|---:|---:|---:|---:|---:|
| Synthetic LAS, baseline | 1,000,000 | 22.414 | 44,614 | 1322 | 439 |
| Synthetic LAS, baseline | 10,000,000 | 203.927 | 49,037 | 1294 | 501 |
| Synthetic LAS, page buffer | 1,000,000 | 18.027 | 55,471 | 1314 | 463 |
| Synthetic LAS, page buffer | 10,000,000 | 170.572 | 58,626 | 1305 | 527 |
| Real MixedConifer LAZ | 37,657 | 2.174 | 17,324 | 1587 | 396 |

Every run had minimum coverage1. At10M, measured phases were18.07s preprocessing,105.14s prediction,4.20s reduction and42.23s CSV output. These single-run comparisons are descriptive, not statistical speedup guarantees. Real sample private commit ended at8.73GiB despite1.55GiB peak working set, demonstrating why process commit and resident memory must be reported separately.

## Benchmark protocol
See benchmarks/operations-results.csv and measured-streaming.csv for actual measurements. Raw RDS results remain in the working directory but large fixtures/outputs are excluded from the source tarball. All synthetic streaming tests use an untrained faithful-width model, 1 Intensity feature scaled by65535, 4 configurable classes, batch2, crop4096, tile20m, halo1m, point overlap.25, reader32768. GPU operations synchronize before/after timed work. Two operation warmups and three timing repetitions; high-resolution C++ steady clock. Full-cloud runs are one measured pass after convolution warmup in a fresh process; timing includes source hash, LAS/LAZ I/O, preprocessing, spooling, all model passes, disk accumulation and CSV output. Synthetic fixture generation and runtime warmup are excluded. The measured synthetic fixtures used minimal LAS headers with point format/count/scale/offset fields; unused bbox/return-count fields were not populated. The benchmark generator now populates those fields too; this header-only correction was not rebenchmarked. Real LAS/LAZ integration was checked separately with rlas-generated files and MixedConifer. Disk cache is uncontrolled, so repeated runs are not controlled cold-cache experiments.

Operation/model benchmarks use B=1, 8 input features, 13 classes, random unit-cube coordinates, radii.1; CPU uses4 torch threads. Search k32 for ball, k3 for interpolation; sampled queries N/4. Model forward uses evaluation mode, backward differentiates mean squared logits. CPU operations were benchmarked at4096; CUDA at4096/16384/65536. FPS is the measured dominant cost at65536 (~1.11s of ~1.24s forward). Optimizing the exact FPS/search baseline further requires additional work; no spatial index acceleration is claimed.

Peak host is Windows process peak working set, including R/torch/DLLs. Private bytes are end-of-run commit, not peak private memory. GPU values are torch allocator peak allocated/reserved memory and exclude driver/context allocations. Operation-run peaks are cumulative session high-water marks, not isolated per-operation incremental peaks. Full-cloud peaks are fresh-process measurements. Pipeline working-buffer estimate46.5MiB does not include runtime/model/caches. One-million and ten-million peak host working sets remained roughly1.3GiB, with complete coverage in both; see CSV for exact values.

The page-buffer optimization reduces disk seeks using a fixed256-record cache. Baseline full prediction measured22.414s for1M and203.927s for10M. Optimized measurements and phase timings are in the streaming CSV. The real-lidar run uses lidR's bundled MixedConifer.laz separately; the model is untrained, so this measures performance/coverage only.

## Remaining limitations and unverified claims
- No official reference tensor fixtures or reference-weight import: full upstream numerical parity and S3DIS accuracy are unverified.
- DALES accuracy must be interpreted with the sampling and split scope in its run report. Spatial generalization, production deployment and prolonged reliability qualification remain unverified.
- Searches are bounded-memory brute-force kernels. FPS uses one CUDA block per cloud. Dense-tile crops follow record order rather than a spatially sorted inner index.
- Generic scale/jitter training is implemented; original S3DIS RGB augmentation/voxelization/height recipe is not reproduced. Dataset schemas and class maps are configurable.
- Mixed precision is disabled. Coordinate gradients are unsupported. Prefix masks work at point-operation level; model training uses equal-sized unpadded crops. Prediction repeats points when padding small crops/batches.
- LAS standard attributes and numeric scalar extra-byte features are supported; vector extra dimensions and writing predictions back into LAS are not implemented. Sidecar output is supported. LAS formats beyond synthetic/DALES format0 and the bundled real sample are source-implemented but not individually fixture-verified.
- Restart is tested with completed tiles/config rejection; process-kill fault injection and multiple concurrent writers are unverified/unsupported. Keep one process per output directory.
- Other NVIDIA architectures, multi-GPU behavior, other Windows toolchain/runtime combinations, Linux and macOS remain unverified. CUDA nondeterminism can prevent bitwise reproducibility.
