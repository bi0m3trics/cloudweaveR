> Historical 0.3.0 validation. Current 0.3.1 uses unmodified Arbor and stock rlas; see `arbor-compatibility.md` and the final release validation report.

# Arbor inventory integration validation — 0.3.0

Tested on Windows / R 4.6.0 / RTX 5080 with the separately versioned Arbor 1.1.5.9001 integration build. No training was performed.

## Raw-file integration check

Input: a 12 m by 12 m raw June 2021 MLS crop (3,532,270 points), processed through the original ScanSect 2000-epoch seed-43 forest weights migrated to CloudWeaver. The point filter retained 2,691,389 points. This deliberately small fixture used a 4 m test plot radius, 2 m context buffer and 1 m scan-edge buffer; it is not the planned LO-03 field validation.

- All retained semantic labels and HAG values exactly match the previous 0.2.1 semantic result. Confidence differences are below 1e-5.
- Attributed LAZ readback preserves every original semantic column exactly, including confidence, standard LAS fields and coordinates.
- Only learned trunk/branch points enter woody instances. Other classes except attached foliage retain treeID 0.
- Attached foliage obeys the 0.5 m direct distance limit.
- Highest assigned Z, lowest attached foliage Z, true QSM root topology and analytic circular plot inclusion were independently checked.
- Native QSM volume equals the sum of pi * radius^2 * cylinder length.
- Native seed-passage, seed-finding, instance and QSF progress remain visible.
- 1 accepted tree; 3 other trees retained in the exclusion audit.

| Stage | Wall seconds |
|---|---:|
| model_load | 0.17 |
| semantic_including_io | 42.27 |
| arbor_inventory | 8.18 |
| export | 6.22 |
| total | 56.84 |

Semantics timing includes I/O. These are workflow validation timings, not an I/O-excluded or cross-machine benchmark.

Accepted fixture tree: DBH 0.3525 m at 1.37 m along the stem, height 14.4618 m, crown base 2.1080 m, QSM volume 1.0894 m3. These values demonstrate the measurement path; they are not field-verified accuracy estimates.

## Native fitting controls

The native Arbor example tree was reconstructed using different RANSAC tolerances. The source routes the supplied tolerance into the actual QSM circle/diameter fitter. Zero tolerance is rejected by the native parameter boundary. Each run independently checks cylinder-volume summation.

| RANSAC tolerance (m) | DBH (m) | QSM volume (m3) | Cylinders |
|---:|---:|---:|---:|
| 0.02 | 0.225107 | 0.456436 | 2353 |
| 0.04 | 0.214721 | 0.477559 | 2353 |
| 0.08 | 0.219840 | 0.488888 | 2352 |

These values are not an accuracy ranking. RANSAC can be stochastic, and changing tolerance need not change recovered size monotonically.

## Regression checks

51 testthat expectations passed: existing forest-neighbor/ground tests and new inventory tests for parameter forwarding, invalid controls, empty inventories, input preservation and authoritative HAG ground support. The existing LAS-interface integration checks also passed.

The deployment includes both model families with unchanged checkpoints. The larger LO-03 input was located at `C:/Users/ajsm/OneDrive/Documents/ChatGPT/ForAINet/LO-03_clipped_ForAINet_3cm.laz`; its full inventory/field-quality assessment is deferred as requested.

## Offline deployment check

The offline installer succeeded in a new private installation with 72 bundled dependencies. CUDA forward, gradient, point-operation and convolution checks passed; both model families loaded. In a fresh R process, the installed inventory-file.R script exposed the native Arbor parameters, accepted a changed RANSAC tolerance, and returned a valid empty inventory. No external package library was required by the receiving installation.

## LO-03 whole-crop inventory

The 30 x 30 m LO-03 file contains 81,022,949 input points; ScanSect-compatible
preprocessing retains 77,981,072. Whole crop with a 1 m scan-edge exclusion yields
32 detected trees and 22 accepted attribute rows. The audit retains two scan-edge
trees, four below the minimum height and four with fitting warnings. Coordinates
are local meters; the input has no usable CRS.

The revised inventory reused the semantic LAZ: reading took 77.56 s, Arbor
measurement 465.51 s and export 163.39 s (706.46 s total). Semantic processing from
the initial raw-file run took 533.28 s including I/O. These are separate stages
from separate runs, not a fresh end-to-end 1 m benchmark. A subsequent publication
repair preserves the two provenance attributes omitted by the original rlas
reader. Its time is logged separately beside the LO outputs. Tree measurements
and instance assignments were not recalculated during that repair.

The release includes the corrected reader, its source and regression coverage.
Crown base remains a geometric proxy based on attached foliage, not a live/dead
foliage determination. Measurements have not been validated against field trees.
