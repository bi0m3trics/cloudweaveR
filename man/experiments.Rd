\name{pointnext_prepare_dales_experiment}
\alias{pointnext_prepare_dales_experiment}
\title{Prepare Reproducible DALES Core and Context Crop Banks}
\description{Build bounded RDS crop banks using only official training tiles, with a separate tile-level validation split. Test feature files are not opened.}
\usage{
pointnext_prepare_dales_experiment(feature_dir, output_dir,
 point_budget=4096L, core_size=8, crop_radius=8, core_budget=2048L,
 context_pool_size=16384L, banks=3L, crops_per_tile=64L,
 validation_crops_per_tile=64L, uniform_fraction=.5, seed=2026L,
 max_tile_points=2e7, feature_schema=NULL, context_cell_size=NULL)
}
\arguments{
\item{feature_dir,output_dir}{Feature manifest folder and exclusive crop cache folder.}
\item{point_budget,core_budget}{Total crop points and maximum supervised core targets per crop.}
\item{core_size,crop_radius}{XY square core edge and surrounding cylinder radius in meters. The radius must exceed the half-diagonal of the core.}
\item{context_pool_size}{Maximum uniformly sampled noncore context candidates; also used by streamed inference.}
\item{banks,crops_per_tile,validation_crops_per_tile}{Training crop banks, training crops per tile per bank, and fixed validation crops per tile.}
\item{uniform_fraction}{Fraction of centers sampled uniformly from labeled points; the remainder sample classes3through7, then instances and points. Validation also uses this stratified protocol.}
\item{seed}{Reproducible cache/split seed.}
\item{max_tile_points}{One-tile host-memory guard.}
\item{feature_schema}{Optional saved predictor schema, such as pointnext_dales_schema(include_intensity=TRUE). NULL retains the eight-channel preset. Preprocessing/software provenance is added to the schema.}
\item{context_cell_size}{Optional spatial weighting cell width in meters. Each context candidate is weighted by inverse occupied-cell population before sampling; no points are removed from the source cloud. Saved in the crop contract and shared by training and prediction. The candidate reservoir remains bounded and uniformly constructed.}
}
\details{Instance IDs choose sample locations only and are never model inputs. Context points are input features but have no supervised loss/metric contribution. Core chunks follow original point order in training and prediction; combined model inputs are shuffled. Validation targets are deduplicated within each original tile. Training cycles banks by epoch with checkpoint dataset-signature checks. All banks have the same count/order of sites. Validation metrics describe stratified sampled core points, not the official full-cloud benchmark.}
\value{Datasets, configuration, contract, crop manifest, supervised training counts and suggested class weights.}
