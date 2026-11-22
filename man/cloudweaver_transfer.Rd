\name{cloudweaver_transfer}
\alias{cloudweaver_transfer}
\title{Fine-tune a compatible lidar checkpoint}
\description{Initialize from compatible weights and train on a new set of labeled blocks.}
\usage{
cloudweaver_transfer(
    checkpoint,
    spec,
    prepared,
    output_dir,
    device = "cuda",
    ...
)
}
\arguments{
\item{checkpoint}{Compatible native checkpoint used for
initialization.}
\item{spec}{A specification created by cloudweaver_model_spec().}
\item{prepared}{List containing train and validation datasets, directly or under datasets.}
\item{output_dir}{Run or prediction output directory.}
\item{device}{Torch device for the model, for example "cuda" or "cpu".}
\item{...}{Named training overrides, including lr, min_lr, weight_decay, batch_size, validation_batch_size, loss, label_smoothing and verbose.}
}
\value{The training result, returned invisibly. The run directory holds training-status.rds and checkpoints/best.pt and checkpoints/latest.pt.}
\examples{
\dontrun{
spec <- cloudweaver_model_spec("forest_tls_mls")
data <- cloudweaver_prepare_forest("scansect-cache", "forest-blocks")
cloudweaver_transfer("models/forest_tls_mls/best.pt", spec, data, "training-run")
}
}
\seealso{\code{\link{cloudweaver_model_spec}}, \code{\link{pointnext_dataset}}, \code{\link{evaluate_pointnext}}}
