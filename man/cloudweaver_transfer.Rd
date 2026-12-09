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
checkpoint <- "models/forest_tls_mls/best.pt"
spec <- cloudweaver_model_spec("forest_tls_mls", epochs = 100L)
# Prepared pointnext_dataset objects must match the loaded checkpoint schema and
# the checkpoint's crop_point_budget. See docs/model-training-guide.md.
data <- readRDS("matching-labeled-blocks.rds")
cloudweaver_transfer(checkpoint, spec, data, "new-transfer-run", lr = 0.0001)
}
}
\seealso{\code{\link{cloudweaver_model_spec}}, \code{\link{pointnext_dataset}}, \code{\link{evaluate_pointnext}}}
