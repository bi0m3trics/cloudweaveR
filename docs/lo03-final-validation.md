# LO-03 final validation — cloudweaverR 0.3.1

Completed November 19, 2026. This run started from the original raw
`LO-03_clipped_ForAINet_3cm.laz`, with fresh native preprocessing and inference.
It used the migrated ScanSect 2,000-epoch seed-43 forest weights, unmodified
Arbor 1.1.5 and stock rlas 1.9.5. No training was performed.

The inventory covers the whole crop with a **1-meter scan-edge exclusion**,
minimum height 2 meters, and minimum measured DBH 1 centimeter. DBH is fitted
at 1.37 meters along the native stem from its ground root. The DBH tolerance cap
is 0.01 meter. Native QSM fitting and volume were not modified.

## Results

- 77,981,072 retained points; 32 detected instances; **26 accepted trees**.
- Fresh semantic labels, coordinates, HAG, `pred_conf`, and `foliage_prob` match
  the earlier LO-03 output exactly, across every retained point.
- Foliage assignment increased from 73.15% to **98.70%**:
  5,747,177 additional points attached; 291,346 remain unassigned.
- All existing woody IDs and directly attached foliage IDs are unchanged.
- Ground, low vegetation, debris and miscellaneous points remain unassigned.
- Inventory LAS extra fields are exactly `pred_label`, `pred_conf`, `hag`,
  `foliage_prob`, and `treeID`. Inventory diagnostics are in sidecars.

`treeID` combines Arbor's wood instances and CloudWeaver's foliage extension.
`foliage_prob` is CloudWeaver's class-4 semantic probability, not Arbor's
likelihood or confidence in the tree assignment.

## Two smaller candidate stems

The two low stems corresponding to the earlier screenshot review are identified
below by tree ID and coordinates so their correspondence can be checked spatially.
The scan-edge tree remains segmented even though it is excluded from the accepted
tree list under the requested 1-meter edge rule.

| Tree ID | X, Y (m) | Height (m) | Main inventory DBH (cm) | Independent diagnostic DBH (cm) | Outcome |
|---|---|---:|---:|---:|---|
| 4 | 2.53, 11.03 | 5.31 | 12.33 | 11.68 | Accepted; flagged QSM volume unavailable |
| 27 | -1.43, -14.45 | 4.71 | Unavailable | 8.36 | Instance retained; excluded by scan-edge rule |

The independent diagnostic refits the actual trunk cross-section; it does not
override the main-run measurement or inclusion decision. RANSAC can produce
small numerical differences between fits. A valid measured DBH is retained even
when native QSM warnings make its volume unavailable. Allometry-only diameters
are not accepted as measured DBH. Fit support is in `small-tree-diagnostics.csv`
and the full tree audit.

## Accepted tree list

| ID | DBH (cm) | Height (m) | Crown base (m) | QSM volume (m3) |
|---:|---:|---:|---:|---:|
| 1 | 33.3 | 18.55 | 2.34 | 0.916 |
| 2 | 28.8 | 16.80 | 2.54 | 0.896 |
| 3 | 28.4 | 17.55 | 2.27 | 0.613 |
| 4 | 12.3 | 5.31 | 1.14 | Unavailable |
| 5 | 33.7 | 19.88 | 8.37 | 0.960 |
| 6 | 42.9 | 17.34 | 2.48 | Unavailable |
| 7 | 39.8 | 19.15 | 1.95 | 1.521 |
| 8 | 26.9 | 16.29 | 5.57 | 0.495 |
| 9 | 27.6 | 17.30 | 8.21 | 0.532 |
| 10 | 28.7 | 19.24 | 9.83 | 0.693 |
| 11 | 34.1 | 17.95 | 5.07 | 0.659 |
| 12 | 43.5 | 20.78 | 5.57 | 1.687 |
| 13 | 20.9 | 18.00 | 2.97 | 0.822 |
| 14 | 35.4 | 16.46 | 1.15 | Unavailable |
| 15 | 34.8 | 18.64 | 1.81 | 1.317 |
| 16 | 30.8 | 15.36 | 2.25 | 0.607 |
| 17 | 28.3 | 14.78 | 1.88 | 0.564 |
| 19 | 31.0 | 15.55 | 1.90 | 0.898 |
| 20 | 34.0 | 18.91 | 1.98 | 1.093 |
| 21 | 27.8 | 18.97 | 3.85 | 0.686 |
| 22 | 35.5 | 18.67 | 2.05 | 1.224 |
| 23 | 37.0 | 18.17 | 2.23 | 1.152 |
| 24 | 38.7 | 19.63 | 2.02 | 4.065 |
| 25 | 29.5 | 16.93 | 3.15 | 0.650 |
| 26 | 39.2 | 19.27 | 1.50 | Unavailable |
| 28 | 27.2 | 18.26 | 6.73 | 0.555 |

Crown base is the lowest connected foliage point above the root; it does not
establish whether foliage is alive. Height uses the highest assigned point.
Full-precision values, DBH fit support, source and volume status are in the CSV.

## Observed wall times

These are workflow times including I/O where named, not controlled comparative
benchmarks. Output validation and previews are additional steps.

| Stage | Seconds |
|---|---:|
| model_load | 0.40 |
| semantic_including_io | 525.39 |
| arbor_inventory | 575.60 |
| export | 145.28 |
| total | 1246.67 |

## Validation limits and artifacts

The pointwise checks demonstrate semantic preservation and instance consistency;
the increased assignment rate is not a ground-truth accuracy score. Touching
crowns can still have ambiguous boundaries. Measurements need field validation.

The output folder contains the attributed LAZ, accepted and audited tree CSVs,
`small-tree-diagnostics.csv`, `validation.json`, `semantic-validation.json`,
parameters, native QSM/log diagnostics, timings and three PNG review images.
Point-level diagnostic sidecars follow the same retained point order as the LAZ.
