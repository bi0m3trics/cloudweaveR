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
\item{input}{Character vector of input LAS or LAZ paths.}
\item{model}{Loaded model or checkpoint path.}
\item{output_dir}{Run or prediction output directory.}
\item{device}{Torch device for the model, for example "cuda" or "cpu".}
\item{suffix}{Output filename suffix.}
\item{...}{Named inference options for cloudweaver_segment(), including threads, batch_size and max_points.}
}
\value{A data frame of completed predictions. The directory contains the segmented clouds, work directories and prediction-summary.csv.}
\examples{
\dontrun{
cloudweaver_predict(c("north.laz", "south.laz"), "models/wui_als/best.pt", "results")
}
}
\seealso{\code{\link{segment_lidar}}}
