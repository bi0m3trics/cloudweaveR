\name{cloudweaveR-package}
\alias{cloudweaveR-package}
\alias{cloudweaveR}
\alias{lidar_workflows}
\docType{package}
\title{cloudweaveR lidar workflows}
\description{Start with the workflow matching your scan and intended output. Distances are in meters.}
\details{Public source and release assets are available at \url{https://github.com/bi0m3trics/cloudweaveR}. Raw forest segmentation/inventory now default to ivf=FALSE, retaining isolated returns. Set ivf=TRUE to restore the previous filter. The old weights were trained with IVF; semantic accuracy with the new default has not been re-evaluated. See the installed preprocessing/release guides and citation("cloudweaveR"). Arbor supplies woody instances and QSM reconstruction; cite citation("arbor") when using inventory.}
\section{Classify and inspect scans}{\itemize{
\item \code{\link{segment_lidar}}: Classify one LAS or LAZ file.
\item \code{\link{cloudweaver_predict}}: Classify several lidar files with one checkpoint.
\item \code{\link{cloudweaver_segment}}: Classify a lidar cloud held in R.
\item \code{\link{view_lidar}}: Inspect a point field in the RStudio Viewer.
}}
\section{Register scans}{\itemize{
\item \code{\link{register_tls_scans}}: Register two scans using geometry.
\item \code{\link{register_tls_scans_semantic}}: Register two scans using forest semantics.
}}
\section{Inventory forest trees}{\itemize{
\item \code{\link{cloudweaver_arbor_parameters}}: Inspect and adjust forest inventory parameters.
\item \code{\link{cloudweaver_inventory_file}}: Measure trees from a raw forest scan.
\item \code{\link{cloudweaver_inventory_las}}: Measure trees from a classified forest cloud.
}}
\section{Prepare, train and evaluate models}{\itemize{
\item \code{\link{cloudweaver_load_model}}: Load a native segmentation checkpoint.
\item \code{\link{cloudweaver_model_families}}: List supported lidar model families.
\item \code{\link{cloudweaver_model_spec}}: Configure a forest or WUI training run.
\item \code{\link{cloudweaver_intensity_contract}}: Declare the encoding of a lidar intensity field.
\item \code{\link{pointnext_dataset}}: Construct a labeled training or evaluation dataset.
\item \code{\link{cloudweaver_prepare_forest}}: Prepare forest training blocks from cloudweaveR cells.
\item \code{\link{cloudweaver_train}}: Train or resume a lidar segmentation model.
\item \code{\link{cloudweaver_transfer}}: Fine-tune a compatible lidar checkpoint.
\item \code{\link{evaluate_pointnext}}: Evaluate a model on labeled blocks.
}}
