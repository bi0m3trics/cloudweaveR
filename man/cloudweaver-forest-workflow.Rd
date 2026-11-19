\name{cloudweaver_process}
\alias{cloudweaver_isolated_voxel_filter}
\alias{cloudweaver_preprocess_forest}
\alias{cloudweaver_arbor_instances}
\alias{cloudweaver_forest_metrics}
\alias{cloudweaver_process}
\title{Native MLS/TLS Forest Processing and Outputs}
\description{Apply ScanSect-compatible isolated-point filtering, ground/HAG
and geometric preprocessing, semantic inference, optional Arbor instances,
and tree/plot summaries with transactional LAS publication.}
\usage{
cloudweaver_isolated_voxel_filter(las, resolution=.01, max_neighbors=1L)
cloudweaver_preprocess_forest(input, output,
 spec=cloudweaver_model_spec("forest_tls_mls"), stage_dir=tempdir(),
 overwrite=FALSE, threads=8L)
cloudweaver_arbor_instances(las, params=NULL)
cloudweaver_forest_metrics(las, output_csv=NULL)
cloudweaver_process(input, model, output_dir, device="cuda",
 stage_dir=tempdir(), instances=FALSE, overwrite=FALSE, threads=8L, ...)
}
\arguments{
\item{las}{A lidR LAS object.}
\item{resolution,max_neighbors}{ScanSect IVF voxel width and maximum retained
27-voxel neighborhood count.}
\item{input,output}{Source and new destination LAS/LAZ paths.}
\item{spec}{Forest preprocessing/model contract.}
\item{stage_dir}{Caller-selected writable staging directory.}
\item{overwrite}{Replace an existing completed output only after validating its
replacement.}
\item{threads}{Native and lidR worker count.}
\item{params}{Optional Arbor parameters.}
\item{output_csv}{Optional tree-level CSV.}
\item{model}{Loaded model or native checkpoint path.}
\item{output_dir}{Workflow output directory.}
\item{device}{Torch device.}
\item{instances}{Run the Arbor learned-semantics instance bridge.}
\item{...}{Prediction controls.}
}
\details{IVF matches ScanSect's definition: the query is included and all
points in the surrounding 3 by 3 by 3 voxels are counted. Forest publication
is staged and validated. Cross-volume publication first copies to a unique
destination-side sibling, validates it, and performs the final rename. Existing
outputs are protected until the replacement is ready.

The Arbor bridge runs native seed passages and instances on trunk and branch
classes only; coarse woody debris is excluded. Foliage attaches first within 0.5 m of
assigned wood, then extends through bounded connected foliage. The exported
treeID includes wood and foliage. Learned labels and standard LAS fields are
preserved. Unmodified Arbor is used through CloudWeaver-owned R adapters. Use \code{cloudweaver_inventory_file()}
for the full native QSM workflow. \code{cloudweaver_forest_metrics()} is a legacy
descriptive summary, not a QSM measurement.}
\value{A filtered LAS, preprocessing record, instance LAS, tree-metric data
frame, or per-file workflow summary, depending on the function.}
