\name{register_tls_scans}
\alias{register_tls_scans}
\title{Register two scans using geometry}
\description{Align the moving scan to a fixed reference in meters using the baseline registration workflow. Inspect overlap and residuals in the JSON report. Both scans must fit in memory.}
\usage{
register_tls_scans(reference, tobealigned, output=NULL, max_distance=10,
    voxel_size=.2, min_overlap=.05, python=NULL)
}
\arguments{
\item{reference}{Fixed reference point-cloud file.}
\item{tobealigned}{Moving point-cloud file.}
\item{output}{New LAS or LAZ path. Defaults beside the segmented or moving input.}
\item{max_distance}{Maximum initial correspondence distance in meters.}
\item{voxel_size}{Initial sampling voxel width in meters.}
\item{min_overlap}{Minimum accepted overlap fraction between zero and one.}
\item{python}{Unused compatibility argument. Registration runs in R and C++.}
}
\note{File inputs support LAS, LAZ, TXT, PTX, PLY and PCD. PTX, PLY and PCD require CloudCompare. See the README for TXT layouts.}
\value{An invisible list with output and report paths. PointSourceID identifies the reference (1) and moving station (2).}
\details{The cloud contains reference points followed by transformed moving points. Only the implemented common standard fields and shared semantic fields are copied; arbitrary extra dimensions and original PointSourceID values are not preserved. The JSON second-scan transform maps original moving coordinates into the original reference frame. Geometric fitting is CPU work. The large record-streaming validation workflow described in the repository is a separate wrapper, not this in-memory API.}
\examples{
\dontrun{
source("examples/lo1-common.R") # source checkout root
inputs <- lo1_inputs()
register_tls_scans(inputs[["C"]], inputs[["1"]], output="results/LO-1-pair.laz")
}
}
\seealso{\code{\link{register_tls_scans_semantic}}}
