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
\examples{
\dontrun{
register_tls_scans("center.laz", "station.laz", output = "aligned.laz")
}
}
\seealso{\code{\link{register_tls_scans_semantic}}}
