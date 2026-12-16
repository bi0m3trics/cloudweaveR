# Stock Arbor compatibility and maintained R adapters

cloudweaveR 0.3.9 continues to use **unmodified Arbor 1.1.5**, installed from
https://github.com/r-lidar/arbor at commit
`a2b487f4a23236a42eec50cb6583a5eae15593ed`. It does not require a fork, patched
DLL, `assignInNamespace()`, or modifications to the user's Arbor installation.
`tools/install-arbor.R` installs that unmodified source. The offline bundle
includes its binary and corresponding GPL source. Historical 0.3.0 patches are
not applied or bundled in the current deployment.

Arbor is authored by Jean-Romain Roussel and licensed GPL (>=3). Cite its
software version alongside cloudweaveR; see [references](references.md).
Raw inventory now defaults to `ivf=FALSE`; use `ivf=TRUE` for the previous
outlier-filtering choice. This changes the input to Arbor, not Arbor's own code.

## What cloudweaveR maintains

| cloudweaveR function | Upstream dependency | Contract to recheck after an Arbor update |
|---|---|---|
| `.cw_arbor_api()` | Public exports and internal `fit_circloid_cpp()` | Fitter arguments `x, from, to, tolerance, complexity`; fit result names and units |
| `.cw_arbor_passages()` | `arbor::segment_semantic()` | Produces passage counts, preserves point order and row identifiers |
| `.cw_arbor_native_params()` | `arbor_parameters_default` and native QSF | Removes the cloudweaveR-only DBH tolerance before native calls |
| `.cw_arbor_dbh()` | `arbor::qsm_dbh()` and internal `fit_circloid_cpp()` | Breast-height position/normal; radius, coverage and inlier fields |
| `.cw_inventory_instances()` | `find_seeds()`, `segment_instance()`, `transfer_attributes()` | `treeID`, foliage/UserData conventions, point order and ID mapping |
| `cloudweaver_inventory_las()` | `qsf()`, `qsf_log()`, `qsm_volume()` | Cylinder topology, root, status codes and native volume units |

The adapters are in `R/arbor-adapters.R`; inventory policy is in
`R/forest-inventory.R` and `R/inventory-quality.R`. They replace the integration
steps inside cloudweaveR, not Arbor's global namespace. The internal fitter is
the most likely compatibility boundary to break. Runtime checks stop on an
unexpected fitter signature. Semantic passage/row checks also fail explicitly.

## Passage accumulation without a custom Arbor build

Stock Arbor exposes passage accumulation through `segment_semantic()`, rather
than a public passage-only function. cloudweaveR calls it on a compact cloud of
**cloudweaveR-labeled trunk/branch points plus synthetic ground support**. Arbor's
temporary wood/foliage classification is then discarded and the cloudweaveR
mask restored before seed detection and woody instance segmentation. Foliage
canopy points never enter this Pathfinder working cloud. This uses more work
than a passage-only upstream API, but leaves Arbor unmodified. Native progress
messages remain visible; a stage named "Semantic segmentation" is this temporary
passage calculation, not a replacement of the exported semantic labels.

## Diameter tolerance: exact scope

`cloudweaver_arbor_parameters()$qsm$ransac_tolerance` is a **cloudweaveR DBH
adapter control**, in meters (default 0.01). It is passed to stock Arbor's
native Orbicular cross-section fitter. It does not reach the hard-coded fitting
tolerance inside native QSM reconstruction. Changing all native QSM fits would
still require an upstream C++ change or patch; this release does neither.

The adapter uses trunk points in a 0.2 m slab around the native breast-height
plane. It requires at least 30 points, 180 degrees of arc and 60% inliers.
The effective tolerance is capped at one quarter of the first fitted radius to
avoid an excessively wide inlier band on small stems. Fit support and effective
tolerance are retained in the tree CSV/audit. Native QSM cylinders and volume
are unchanged by this adapter. A native QSM warning makes volume unavailable
in the inventory, while a separately supported DBH can still be retained.

Defaults now allow a **1 cm measurable DBH**, **0.5 cm measurable radius**, and
**1 cm inventory DBH cutoff**. Passing a threshold is permission to attempt a
fit, not proof that the scan resolves a stem. Allometry alone is never described
as a measured DBH.

## Upgrade procedure

1. Review changes to the upstream functions and fields in the table.
2. Install the proposed upstream Arbor in an isolated R library.
3. Run `Rscript tools/test-source.R`, including the real Orbicular cylinder test.
4. Repeat LO-03 with the same semantics and parameters. Compare woody IDs,
   fixed foliage anchors, DBH support, flags and volumes before changing the pin.
5. Update the supported commit, dependency manifests and validation report.

Source CI installs the pinned upstream commit. An untested newer Arbor release
is not automatically equivalent just because its exported function names match.
