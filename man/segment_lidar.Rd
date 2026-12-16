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
\item{...}{Named options for cloudweaver_segment(), including ivf (FALSE by default), ground_method, threads, batch_size and max_points.}
}
\note{File inputs support LAS, LAZ, TXT, PTX, PLY and PCD. PTX, PLY and PCD require CloudCompare. See the README for TXT layouts.}
\value{The segmented lidR LAS object and requested LAS/LAZ. Forest fields include pred_label, pred_conf, hag in meters, and foliage_prob (class-4 probability). Forest IVF is off by default; ivf=TRUE retains only points passing the isolated-voxel filter. Compact exports retain standard fields but omit other input extra dimensions.}
\examples{
\dontrun{
source("examples/lo1-common.R") # run from source checkout root
inputs <- lo1_inputs()
segment_lidar(inputs[["C"]], lo1_forest_model(), output="results/LO-1/central-semantic.laz")
}
}
\seealso{\code{\link{cloudweaver_segment}}, \code{\link{cloudweaver_predict}}}
