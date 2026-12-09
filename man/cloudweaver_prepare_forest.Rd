\name{cloudweaver_prepare_forest}
\alias{cloudweaver_prepare_forest}
\title{Prepare forest training blocks from cloudweaveR cells}
\description{Import labeled cloudweaveR cell caches and construct training, validation and held-out test blocks. Validation cells are split from the training set.}
\usage{
cloudweaver_prepare_forest(
    cache_dir,
    output_dir,
    point_budget = 16384L,
    train_crops_per_cell = 8L,
    validation_crops_per_cell = 8L,
    test_crops_per_cell = 8L,
    validation_fraction = 0.20,
    crop_radius = 8,
    seed = 43L,
    feature_preset = c("eigen7", "eigen12"),
    threads = 8L
)
}
\arguments{
\item{cache_dir}{cloudweaveR run directory containing spatial-cell manifests and
NPZ cells.}
\item{output_dir}{New or contract-compatible native crop directory.}
\item{point_budget}{Number of points budgeted per block.}
\item{train_crops_per_cell}{Crop
counts per selected cell.}
\item{validation_crops_per_cell}{Crop
counts per selected cell.}
\item{test_crops_per_cell}{Crop
counts per selected cell.}
\item{validation_fraction}{Fraction of original training cells reserved for
validation. Original test cells remain held out.}
\item{crop_radius}{XY radius in meters.}
\item{seed}{Split and crop seed.}
\item{feature_preset}{Forest feature schema to generate: eigen7 or eigen12.}
\item{threads}{Number of worker threads.}
}
\value{A list of prepared datasets, class weights, manifests and preparation settings.}
\examples{
\dontrun{
data <- cloudweaver_prepare_forest("cloudweaver-cache", "forest-blocks")
}
}
\seealso{\code{\link{cloudweaver_train}}, \code{\link{pointnext_dataset}}}
