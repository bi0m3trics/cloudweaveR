\name{register_tls_scans_semantic}
\alias{register_tls_scans_semantic}
\title{Register two scans using forest semantics}
\description{Use a forest checkpoint to classify two raw TLS or MLS scans, or omit the model when both inputs already have pred_label and hag. Align the moving scan to a fixed reference in meters using the baseline registration workflow. Inspect overlap and residuals in the JSON report. Both scans must fit in memory.}
\usage{
register_tls_scans_semantic(reference, tobealigned, model=NULL, output=NULL,
    device="cuda", python=NULL, ...)
}
\arguments{
\item{reference}{Fixed reference point-cloud file.}
\item{tobealigned}{Moving point-cloud file.}
\item{model}{Native checkpoint path or loaded model. For semantic registration,
omit the model when both inputs already have forest pred_label and hag fields.}
\item{output}{New LAS or LAZ path. Defaults beside the segmented or moving input.}
\item{device}{Torch device for the model, for example "cuda" or "cpu".}
\item{python}{Unused compatibility argument. Registration runs in R and C++.}
\item{...}{Named inference options for cloudweaver_segment(), including threads, batch_size and max_points.}
}
\note{File inputs support LAS, LAZ, TXT, PTX, PLY and PCD. PTX, PLY and PCD require CloudCompare. See the README for TXT layouts.}
\value{For raw scans the merged file retains pred_label, pred_conf, hag, and foliage_prob. Unpredicted rows carry 255 for the class and -9999 for floating-point fields. Preclassified scans retain their shared semantic fields. An invisible list with output and report paths. PointSourceID identifies the reference (1) and moving station (2).}
\details{The output merges both inputs and does not preserve arbitrary extra dimensions or original PointSourceID values. device controls neural classification; geometric fitting remains on CPU. Raw classification accepts ivf=FALSE (default) or TRUE through the named inference options. Existing classified input skips raw preprocessing. This method expects forest classes, not WUI classes.}
\examples{
\dontrun{
source("examples/lo1-common.R") # source checkout root
inputs <- lo1_inputs()
register_tls_scans_semantic(inputs[["C"]], inputs[["1"]], model=lo1_forest_model(),
  output="results/LO-1-semantic-pair.laz", ivf=FALSE)
}
}
\seealso{\code{\link{register_tls_scans}}}
