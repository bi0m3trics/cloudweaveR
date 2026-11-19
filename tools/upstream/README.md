# Unmodified dependency source

The Windows bundle uses stock rlas 1.9.5 and unmodified Arbor 1.1.5 from
https://github.com/r-lidar/arbor at commit
`a2b487f4a23236a42eec50cb6583a5eae15593ed`.
Their corresponding GPL sources travel with the release, not in Git history.
CloudWeaver's R adapters live in `R/arbor-adapters.R`; no dependency patch is
applied. See `docs/arbor-compatibility.md` for the maintained boundaries.
