\name{cloudweaver_prepare_forest}
\alias{cloudweaver_prepare_forest}
\title{Prepare Native Forest Training Crops from ScanSect Caches}
\description{Import frozen, deterministic ScanSect seven-class spatial-cell
caches without Python and create native R training, validation, and held-out
test datasets.}
\usage{
cloudweaver_prepare_forest(cache_dir, output_dir, point_budget=16384L,
 train_crops_per_cell=8L, validation_crops_per_cell=8L,
 test_crops_per_cell=8L, validation_fraction=.20, crop_radius=8,
 seed=43L)
}
\arguments{
\item{cache_dir}{ScanSect run directory containing spatial-cell manifests and
NPZ cells.}
\item{output_dir}{New or contract-compatible native crop directory.}
\item{point_budget}{Fixed points per crop.}
\item{train_crops_per_cell,validation_crops_per_cell,test_crops_per_cell}{Crop
counts per selected cell.}
\item{validation_fraction}{Fraction of original training cells reserved for
validation. Original test cells remain held out.}
\item{crop_radius}{XY radius in meters.}
\item{seed}{Split and crop seed.}
}
\details{The importer reads NumPy arrays directly in R, verifies the seven
class and seven feature contract, and never imports Python. Training centers
are class-balanced. Validation is selected only from original training cells;
the original ScanSect test cells are not used for model selection.}
\value{A list containing train, validation, and test pointnext datasets, class
weights, manifests, and the immutable import contract.}
