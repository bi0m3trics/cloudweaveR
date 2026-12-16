# LO-1 example checks, 2026-12-16

The supplied four-file archive was verified against `examples/LO-1-manifest.csv`.
The full geometry example completed all three C-reference pairs and assembled
each scan once: **18,182,493 observations**.

The semantic example completed on a common **40 m XY window**, using the unchanged
forest checkpoint, PTD and `ivf=FALSE`, on RTX 5080 with the matched runtime in
`settings.dcf`. See `window-bounds.csv` for the exact data-derived bounds. It
retained **11,492,259 observations** across the four cropped inputs. Checks
compared every retained row's standard attributes except the terrain-updated
Classification field, and verified valid class codes, confidence/probability
ranges and nonnegative finite HAG. Replaying semantic pair registration on the
same classified files reproduced the rigid poses within 1e-10.

`geometry-full-pairs.csv` and `semantic-window-pairs.csv` contain package-held-out
overlap and within-radius NN RMSE, not overall registration error. They use
different input extents and pathway settings and must not be interpreted as a
controlled geometry-versus-semantics accuracy comparison. The point validation
table is `semantic-window-points.csv`.

The initial full-file semantic run was intentionally stopped after confirming
GPU execution because it required many thousands of crops per scan. Full-file
semantic completion and full LO-1 inventory/QSM execution are **not verified**.
The central-cloud classifier was exercised by the windowed semantic workflow;
there was no additional complete full-file standalone segmentation run.

The source scans contain zero ReturnNumber/NumberOfReturns metadata. Read warnings
were observed in both inputs and outputs; those values were preserved. Replay
also reported merging differing offsets onto the reference grid. Independent
point/attribute checks passed. No survey control or labeled semantic ground
truth was supplied, so these checks establish execution/retention/replay rather
than semantic F1/IoU, DBH accuracy or external registration accuracy.
