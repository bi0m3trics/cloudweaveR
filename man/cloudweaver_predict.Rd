\name{cloudweaver_predict}
\alias{cloudweaver_predict}
\title{Classify several lidar files with one checkpoint}
\description{Process one input file at a time using the same model. Each input needs a distinct output stem.}
\usage{
cloudweaver_predict(
    input,
    model,
    output_dir,
    device = "cuda",
    suffix = "_cloudweaver",
    ...
)
}
\arguments{
\item{input}{Character vector of input point-cloud paths.}
\item{model}{Loaded model or checkpoint path.}
\item{output_dir}{Run or prediction output directory.}
\item{device}{Torch device for the model, for example "cuda" or "cpu".}
\item{suffix}{Output filename suffix.}
\item{...}{Named options for cloudweaver_segment(), including ivf (FALSE by default), ground_method, threads, batch_size and max_points.}
}
\note{File inputs support LAS, LAZ, TXT, PTX, PLY and PCD. PTX, PLY and PCD require CloudCompare. See the README for TXT layouts.}
\value{A data frame of completed predictions. The directory contains the segmented clouds, work directories and prediction-summary.csv.}
\examples{
\dontrun{
source("examples/lo1-common.R") # source checkout root
inputs <- lo1_inputs()
cloudweaver_predict(inputs["C"], lo1_forest_model(), "results/LO-1/prediction")
}
}
\seealso{\code{\link{segment_lidar}}}
