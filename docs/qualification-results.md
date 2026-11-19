# Initial 100-epoch qualification results

These are qualification measurements on one Windows 11 workstation (RTX 5080
16 GB, driver 621.24, R 4.6.0). They are not universal hardware claims and are
not the complete official DALES benchmark.

## Forest TLS/MLS eigen7

The native model completed 100 epochs in 75 minutes 37 seconds. Epoch 83 was
selected by validation mIoU (0.4328). Its separate uniform 8 m test-crop result
was accuracy 0.6636, macro F1 0.5446, and mIoU 0.4039.

For the direct comparison, `tools/export-scansect-test-crops.py` reproduced the
legacy ScanSect sampling policy. All seven class-support counts exactly match
the frozen legacy evaluation, proving that both checkpoints were scored on the
same 240 crops and 3,932,160 point appearances.

| Forest checkpoint | Epochs | Accuracy | Macro F1 | mIoU |
|---|---:|---:|---:|---:|
| ScanSect official OpenPoints | 2,000 | 0.7459 | 0.6812 | 0.5394 |
| cloudweaverR native | 100 | 0.5839 | 0.4076 | 0.2846 |

The initial native checkpoint fails the replacement gate. Training duration,
validation split, optimizer-update count, R model implementation, and precision
all differ, so the accuracy gap cannot be attributed to C++ alone. The legacy
checkpoint remains the production accuracy reference while native parity and a
longer controlled training run are investigated.

## Model-only forest runtime

Three fresh-process repetitions used resident CUDA tensors with batch 8,
16,384 points per crop, three warm-ups, and ten timed forwards. Legacy inference
uses its deployed FP16 autocast path; native inference is currently FP32.

| Median | OpenPoints FP16 | Native FP32 | Native / legacy |
|---|---:|---:|---:|
| Points/second | 3,889,136 | 824,352 | 0.212 (4.72x slower) |
| Process RSS | 1,224.1 MB | 1,132.1 MB | 0.925 |
| Peak CUDA allocation | 504.1 MB | 3,530.1 MB | 7.003 |

The native route is currently slower and uses much more GPU memory on this
workload, although host RSS is modestly lower. Mixed precision plus profiling
and optimization of search, grouping, FPS, and interpolation kernels are the
next performance priorities. Raw repetitions are in
`benchmarks/forest-runtime-comparison.csv`; the JSON records remain with the
run artifacts.

## DALES ALS

Historical one-tile full-resolution results remain: raw9 F1/mIoU 0.6656/0.5693,
voxel9 0.7432/0.6542, and experimental shape12 0.6189/0.5305. On the new fixed
64-crop paired set their respective F1/mIoU scores are 0.4139/0.3545,
0.4440/0.3834, and 0.4267/0.3652. The fixed-crop set is a controlled relative
comparison, not a substitute for the historical full-tile results.

The eigen13 model completed 100 epochs with 7,443 seconds of recorded epoch
time (median 69.5 seconds/epoch). Epoch 91 was selected by validation mIoU
(0.7241; macro F1 0.8259). Peak training process RSS was 1,692.3 MB and peak
CUDA allocation was 1,586.6 MB.

All four checkpoints were then evaluated in fresh processes on the same fixed
64-crop set (262,144 point appearances from one selected official test tile):

| DALES checkpoint | Channels | Accuracy | Macro F1 | mIoU | Points/s | Host peak MB | CUDA peak MB |
|---|---:|---:|---:|---:|---:|---:|---:|
| raw9 | 9 | 0.8479 | 0.4139 | 0.3545 | 77,101 | 1,182.0 | 264.7 |
| voxel9 | 9 | 0.8663 | 0.4440 | 0.3834 | 78,019 | 1,210.5 | 281.7 |
| shape12 | 12 | 0.8556 | 0.4267 | 0.3652 | 76,875 | 1,211.5 | 267.9 |
| eigen13 | 13 | **0.8796** | **0.4698** | **0.4067** | **86,516** | 1,195.3 | 283.4 |

Against the strongest older fixed-crop result (voxel9), eigen13 improves
accuracy by 0.0132, macro F1 by 0.0257, and mIoU by 0.0233. It is 10.9%
faster on this benchmark, uses 1.3% less host RSS, and uses 0.6% more peak CUDA
allocation. This controlled result is encouraging, but it is one tile and does
not supersede the older full-tile measurements or constitute the complete
official 11-tile DALES benchmark. Exact values are in
`benchmarks/dales-fixed-crop-comparison.csv`.
