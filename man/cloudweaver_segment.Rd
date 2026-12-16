\name{cloudweaver_segment}
\alias{cloudweaver_segment}
\title{Classify a lidar cloud held in R}
\description{Apply checkpoint-specific preprocessing and inference to a lidR LAS in metric coordinates. Supply a dedicated work directory to reuse compatible intermediate results.}
\usage{
cloudweaver_segment(las,model,output=NULL,work_dir=tempfile('cloudweaveR-'),spatial_votes=3L,threads=8L,max_points=2e7,read_points=32768L,memory_budget_mb=256,batch_size=2L,voxel_size=NULL,voxel_origin=c(0,0,0),voxel_features=c('full','voxel'),spatial_engine=c('batched','reference'),reference_batch_size=2L,
    ground_method=c('ptd','csf'),cache_prepared=FALSE,ivf=FALSE)
}
\arguments{
\item{las}{lidR LAS object, such as the result of lidR::readLAS().}
\item{model}{A loaded model returned by cloudweaver_load_model().}
\item{output}{Optional new LAS/LAZ file. Existing outputs are rejected.}
\item{work_dir}{Exclusive persistent folder for features, bounded prediction buffers and restart metadata.}
\item{spatial_votes}{Reproducible context/order samples per core; class probabilities are averaged.}
\item{ground_method}{Ground classifier for the cloudweaveR forest voxel checkpoint. PTD uses progressive TIN densification. Select CSF to reproduce the checkpoint's training preprocessing. Use separate work directories for the two methods.}
\item{cache_prepared}{Write the full prepared forest LAS to full-features.rds for reuse. Defaults to FALSE. Compatible existing caches can still be read.}
\item{ivf}{Apply the released forest isolated-voxel filter. Defaults to FALSE to retain isolated points. TRUE restores the prior 0.01 m cell/27-cell count filter. This changes inference preprocessing, not the checkpoint's training metadata. Use a fresh work directory when changing it. TRUE is rejected for unsupported model paths.}
\item{threads}{Number of worker threads.}
\item{max_points}{Maximum number of input points allowed for preprocessing.}
\item{read_points}{Number of rows per inference read chunk on streaming paths.}
\item{memory_budget_mb}{Approximate buffer budget in megabytes for streamed inference. The LAS object and model require additional memory.}
\item{batch_size}{Number of crops processed in an inference batch. With a forest KNN checkpoint, omitting this argument selects 16. Set a smaller value for devices with less memory.}
\item{voxel_size}{Optional positive cubic voxel width in meters. NULL uses the checkpoint's saved voxel contract when present, otherwise ordinary full-cloud prediction.}
\item{voxel_origin}{Fixed length-three grid origin, in original coordinate units.}
\item{voxel_features}{full computes geometric features on the full cloud before retaining representatives; voxel recomputes features after sampling. Both are inference changes relative to the existing raw-cloud checkpoint.}
\item{spatial_engine}{Core/context execution engine. Batched execution shares crop batches across tiles, caches spool cells within the buffer budget, and prepares the next batch during CUDA work. Reference reproduces the previous tile-local execution. Does not change the cloudweaveR forest path. Use a new work directory when changing engines.}
\item{reference_batch_size}{Legacy batch size whose singleton tail groups are retained during batched execution. Defaults to the released WUI setting of 2. Full groups can still combine across tiles. This control is part of the restart configuration.}
}
\value{A segmented LAS. Supplying output writes compact public fields to disk. Forest foliage_prob is the class-4 probability. With ivf=FALSE all input points are retained on the released forest path; TRUE removes isolated points. Other input extra dimensions are omitted from compact exports.}
\examples{
\dontrun{
source("examples/lo1-common.R") # source checkout root
inputs <- lo1_inputs()
m <- cloudweaver_load_model(lo1_forest_model())
cloudweaver_segment(lidR::readLAS(inputs[["C"]]), m, output="results/LO-1/central-semantic.laz")
}
}
\seealso{\code{\link{segment_lidar}}, \code{\link{cloudweaver_load_model}}}
