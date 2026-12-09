\name{segment_lidar}
\alias{segment_lidar}
\title{Classify one point-cloud file}
\description{Apply a forest checkpoint to TLS or MLS data, or a WUI checkpoint to ALS data. Input coordinates must be in meters. The default output is a sibling file ending in _segmented.laz.}
\usage{
segment_lidar(input, model, output = NULL, device = "cuda", ...)
}
\arguments{
\item{input}{One input point-cloud path.}
\item{model}{Native checkpoint path or loaded forest or WUI model.}
\item{output}{New LAS or LAZ path. The default appends _segmented.laz to the input stem.}
\item{device}{Torch device for the model, for example "cuda" or "cpu".}
\item{...}{Named inference options for cloudweaver_segment(), including threads, batch_size and max_points.}
}
\note{File inputs support LAS, LAZ, TXT, PTX, PLY and PCD. PTX, PLY and PCD require CloudCompare. See the README for TXT layouts.}
\value{The segmented lidR LAS object. The function also writes the requested LAS or LAZ. Forest output includes pred_label, pred_conf, hag in meters, and foliage_prob (the class-4 probability). cloudweaveR forest inference retains the points that pass its isolated-voxel filter.}
\examples{
\dontrun{
segment_lidar("forest.laz", "models/forest_tls_mls/best.pt")
segment_lidar("airborne.laz", "models/wui_als/best.pt")
}
}
\seealso{\code{\link{cloudweaver_segment}}, \code{\link{cloudweaver_predict}}}
