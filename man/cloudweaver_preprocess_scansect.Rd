\name{cloudweaver_preprocess_scansect}
\alias{cloudweaver_preprocess_scansect}
\title{Native ScanSect-compatible raw forest preprocessing}
\usage{cloudweaver_preprocess_scansect(las, threads = 8L,
  settings = .cloudweaver_scansect_preprocessing())}
\arguments{
\item{las}{Raw lidR LAS object; source elevations and retained attributes are preserved.}
\item{threads}{Positive number of native interpolation workers.}
\item{settings}{Versioned settings for the original ScanSect forest pipeline. Unsupported contracts are rejected.}
}
\description{Applies the 1 cm isolated-voxel filter, adaptive lowest-point candidate grid, pinned CSF 1.1.7 ground classification, 10 cm terrain-vertex thinning, Qhull Delaunay terrain interpolation, and nearest-ground extrapolation. HAG is clamped and rounded to float32. Computation uses R and native C++ without ScanSect caches or Python.}
\value{Filtered LAS with ground Classification, float HAG, and a cloudweaver_preprocessing audit attribute.}
\details{Matching the original forest checkpoint requires matching its retained point population. The 27-voxel IVF counts the query point. Candidate ties follow ScanSect's two-million-point chunk order. CSF uses OpenMP with OMP_NUM_THREADS when set, otherwise the host logical processor count, matching the ScanSect wheel. Its shared cloth constraints can introduce variation between runs. Semantic geometric predictors are calculated subsequently on the localized float32 voxel representatives.}

