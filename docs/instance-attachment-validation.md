> The final raw-input rerun, stock dependency checks and small-tree outcomes are in [LO-03 final validation](lo03-final-validation.md). The fixed-semantics comparison below records the earlier diagnostic run.

# Instance attachment correction: LO-03, 0.3.1

The previous direct-only attachment left 6,038,523 of 22,491,663 foliage points
without a tree ID (26.85%). Trunk and branch assignment was 95.82% and 98.54%.
The semantic labels were present; the 0.5 m leaf-to-wood cutoff truncated crowns.

The replacement retains Arbor's woody instances and direct foliage anchors,
then fills missing foliage IDs through a foliage-only voxel graph. LO-03 used
the default 0.1 m voxel, 0.2 m maximum representative gap, and 5 m path limit.
There were 578,925 foliage voxels. This attached 5,747,177 additional points,
leaving 291,346 foliage points unassigned: 98.70% foliage assignment overall.
Ground, low vegetation, debris and miscellaneous points are not graph nodes.

Regression tests exercise paths beyond the former direct cutoff, disconnected
foliage, path limits, competing tree anchors, immutable existing assignments,
invalid settings, and LAS/LAZ export preserving caller data and confidence while
omitting pred_direct and pred_rep_id. Existing source tests also pass.

The LO run reuses the previously computed semantic LAZ and retains whole-crop
inventory with a 1 m scan-edge exclusion. No weights, semantic preprocessing or
training settings changed. Workflow time is logged separately from validation.
The output validation.json records the independent pointwise comparison and
attribute aggregation once export is complete.

This is a coverage and consistency correction, not a field-validated accuracy
score. Touching crowns and absent/misclassified wood remain possible sources of
instance errors. Foliage connectivity is spatial evidence, not proof that every
attached point belongs to the correct biological tree. Tree ID 0 should be
hidden or colored separately in a categorical instance review; a continuous
rainbow color scale makes the background and low-numbered IDs hard to separate.

foliage_link_m is an attachment diagnostic in meters. It is the straight-line
leaf-to-wood distance for direct anchors, and accumulated graph path plus endpoint
offsets for newly attached foliage. -1 indicates non-foliage or no attachment.
The value is not confidence, a crown radius, or a measured branch length.
