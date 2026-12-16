# Unmodified dependency source

The Windows bundle uses stock rlas 1.9.5 and unmodified Arbor 1.1.5 from
https://github.com/r-lidar/arbor at commit
`a2b487f4a23236a42eec50cb6583a5eae15593ed`.
Their corresponding GPL sources travel with the release, not in Git history.
cloudweaveR's R adapters live in `R/arbor-adapters.R`; no dependency patch is
applied. See `docs/arbor-compatibility.md` for the maintained boundaries.

The public repository does not contain these ignored `.tar.gz` files. Supply
the matching sources before running the Windows release builder; it checks for
them explicitly. Public hosting is not a substitute for including corresponding
source with GPL binaries. Stock rlas source is available from its package
distribution/repository at https://github.com/r-lidar/rlas. Build Arbor's source
archive from the pinned unmodified commit using `R CMD build`; preserve version,
license and notices. Verify the packaged binary matches that source.

Arbor is authored by Jean-Romain Roussel. Cite the software version and keep its
GPL (>=3) notice; see [references](../../docs/references.md) and
[release checklist](../../docs/releasing.md). No fork or patched Arbor DLL is
required by cloudweaveR 0.3.9.
