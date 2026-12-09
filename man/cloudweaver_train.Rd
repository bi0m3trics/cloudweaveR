\name{cloudweaver_train}
\alias{cloudweaver_train}
\title{Train or resume a lidar segmentation model}
\description{Train from a model specification and spatially separate training and validation blocks. Supply latest.pt in resume to continue an interrupted run with its optimizer state.}
\usage{
cloudweaver_train(
    spec,
    prepared,
    output_dir,
    device = "cuda",
    init_checkpoint = NULL,
    resume = NULL,
    ...
)
}
\arguments{
\item{spec}{A specification created by cloudweaver_model_spec().}
\item{prepared}{List containing train and validation datasets, directly or under datasets.}
\item{output_dir}{Run or prediction output directory.}
\item{device}{Torch device for the model, for example "cuda" or "cpu".}
\item{init_checkpoint}{Compatible native checkpoint used for
initialization.}
\item{resume}{Exact-run checkpoint including optimizer/scheduler state.}
\item{...}{Named training overrides, including lr, min_lr, weight_decay, batch_size, validation_batch_size, loss, label_smoothing and verbose.}
}
\value{The training result, returned invisibly. The run directory holds training-status.rds and checkpoints/best.pt and checkpoints/latest.pt.}
\examples{
\dontrun{
spec <- cloudweaver_model_spec("forest_tls_mls")
data <- cloudweaver_prepare_forest("cloudweaver-cache", "forest-blocks")
cloudweaver_train(spec, data, "training-run")
}
}
\seealso{\code{\link{cloudweaver_model_spec}}, \code{\link{pointnext_dataset}}, \code{\link{evaluate_pointnext}}}
