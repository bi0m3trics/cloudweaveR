# Optional 14 cm voxel prediction: measured validation

Date: 2026-10-22. Windows 11 x64, i7-14700F, RTX 5080 16 GB sm_120, driver 616.92. R 4.6.0, torch 0.17.0, LibTorch 2.8.0+cu128, cloudweaverR 0.1.1. Rtools45 CPU sampler; unchanged MSVC 19.44/NVCC 13.3 CUDA model backend.

Frozen checkpoint SHA256: 6613f7b028caf09d2b3ffcfb9d41cc3ec8b1373ee92ce11281a592c63084ad31

The model was not retrained. Twelve 24 x 24 m windows were selected from the first and last unique validation core in each of the six fixed validation sites. Crops were originally stratified for rare classes; this diagnostic is not representative random-area sampling or an official DALES test benchmark. Only the central 8 x 8 m core is scored, using the same original point IDs in both arms. Full-tile precomputed HAG/k=20 anisotropy/normals and original intensity are retained to isolate network sampling and propagation. Recomputing features after voxelization was correctness-tested but not accuracy-evaluated here.

Window points: 315,929; representatives: 256,734 (81.26% retained). Scored core points: 39,862; direct core predictions after sampling: 32,999. Mapping coverage 100%; maximum point-to-representative distance 0.2093 m.

| Method | Accuracy | Macro F1 | Macro IoU |
|---|---:|---:|---:|
| raw | 95.07% | 82.31% | 73.77% |
| voxel | 94.83% | 80.98% | 72.67% |

| Class | Support | Raw F1 | Voxel F1 |
|---|---:|---:|---:|
| ground | 19597 | 97.70% | 97.68% |
| vegetation | 12731 | 93.10% | 92.77% |
| cars | 161 | 70.08% | 55.23% |
| trucks | 870 | 98.25% | 96.76% |
| power_lines | 206 | 78.24% | 83.70% |
| fences | 220 | 38.22% | 36.05% |
| poles | 341 | 86.71% | 90.00% |
| buildings | 5736 | 96.18% | 95.69% |

Voxel sampling reduced macro F1 by 1.33 percentage points and IoU by 1.10 points in this limited diagnostic. Cars declined most; power lines and poles improved. Voxel prediction remains disabled by default. These data do not establish cross-density generalization; they show that inference-only density reduction is not a universal improvement for this checkpoint. A future training experiment should voxelize train and validation consistently before crop-bank creation, keep the same feature policy at inference, and compare on held-out sites. No new 100-epoch training run was started.

Summed prediction-engine timings: raw 27.31 s; voxel 21.62 s. These include input LAS hashing, spooling, GPU inference, probability reduction and CSV output. They exclude source-window decompression, feature generation, representative LAS writing, voxel sampling and final full-cloud LAZ export. GPU synchronized before and after each arm; three votes, batch two, 4096 input points/crop, at most 2048 core points, 8 m square core/8 m context cylinder, fixed 3 m grouping radius. No explicit model warmup; first window includes cold effects. Concurrent build/check activity occurred; timings are exploratory.

CPU native sampler synthetic benchmark: 1M points 0.33 s; 10M points 9.60 s. Uniform XYZ in a 50 m cube, 0.14 m voxels, 1000-point warmup, input generation excluded, output allocations included. 10M-point process lifetime peak working set 1.592 GiB, including R/runtime and input/output. No GPU is used for voxel sampling. These are not complete prediction throughput measurements.

Source sampler is expected linear time with linear host auxiliary memory, not out-of-core preprocessing. Model inference uses disk-backed probability reduction; no full-cloud N x class probability matrix is added. Native sampler is tested on 1M and 10M synthetic points; complete new voxel prediction is measured only on the validation windows, not a 10M-point cloud. Another computer/GPU/runtime remains unverified.

Artifacts: results.rds, selected-crops.csv, windows.csv, raw-per-class.csv, voxel-per-class.csv and per-window result.rds. Reproduction script: workspace validate-cloudweave-voxel.R. Package correctness tests: tests/voxel.R and tests/las-interface.R. Source/Windows transfer archives: cloudweaverR/transfer/cloudweaverR_0.1.1.*. The existing epoch-81 model and original segmented target LAZ are unchanged.
