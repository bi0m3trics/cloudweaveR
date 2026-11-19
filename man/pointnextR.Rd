\name{cloudweaverR}
\alias{cloudweaverR}
\alias{pointnext_s}
\alias{pointnext_dataset}
\alias{train_pointnext}
\alias{evaluate_pointnext}
\alias{predict_pointnext}
\alias{predict_pointnext_las}
\alias{predict_pointnext_stream}
\alias{save_pointnext}
\alias{load_pointnext}
\alias{pointnext_backend_info}
\alias{pointnext_native_load}
\alias{pointnext_proof}
\alias{pointnext_metrics}
\alias{pointnext_las_reader}
\alias{pointnext_fps}
\alias{pointnext_ball_query}
\alias{pointnext_knn}
\alias{pointnext_group}
\alias{pointnext_interpolate}
\title{PointNeXt-S Semantic Segmentation}
\description{Train and predict semantic classes with R torch modules and an explicitly loaded CPU/CUDA native backend. The architecture follows OpenPoints commit db31e0d. This package is not production validated.}
\usage{
pointnext_s(in_channels=4L, classes=seq_len(13), device="cpu", width=32L,
 radius=.1, neighbors=32L, dropout=.5, feature_schema=NULL, radius_scaling=2)
pointnext_dataset(blocks, sites, point_budget=4096L, feature_schema=NULL)
train_pointnext(model, training, validation, epochs=100L, lr=.01,
 min_lr=1e-5, weight_decay=1e-4, class_weights=NULL, ignore=NULL,
 label_smoothing=.2, seed=1L, augment=TRUE, checkpoint_dir="checkpoints",
 resume=NULL, max_epochs_this_run=epochs, batch_size=1L,
 validation_batch_size=batch_size, verbose=TRUE,
 loss=c("ce","ce_lovasz","focal"), focal_gamma=2, lovasz_weight=1,
 selection_metric=c("IoU","F1"))
evaluate_pointnext(model, dataset, ignore=NULL, batch_size=1L)
predict_pointnext(model, xyz, features, probabilities=TRUE)
predict_pointnext_las(model, path, output_dir, ...)
predict_pointnext_stream(model, reader, output_dir, source_id, tile_size=20,
 halo=2, point_budget=4096L, overlap=.25, read_points=65536L,
 memory_budget_mb=512, probabilities=FALSE, weighting=c("uniform","center"),
 batch_size=1L, crop_contract=NULL, spatial_votes=1L)
save_pointnext(model, path, optimizer=NULL, epoch=0L, scheduler=NULL,
 training=NULL, best=-Inf)
load_pointnext(path, device="cpu", resume=FALSE)
pointnext_backend_info()
pointnext_native_load(path=NULL)
pointnext_proof(device="cuda")
pointnext_metrics(truth, prediction, classes, ignore=NULL)
pointnext_las_reader(path, feature_names)
pointnext_fps(x, n, lengths=NULL)
pointnext_ball_query(x, q, radius, k=32L, lengths=NULL, query_lengths=NULL)
pointnext_knn(x, q, k=3L, lengths=NULL, query_lengths=NULL)
pointnext_group(features, indices)
pointnext_interpolate(features, xyz, query, lengths=NULL, query_lengths=NULL)
}
\arguments{
\item{in_channels,classes}{Number of feature channels and unique original class labels.}
\item{device}{R torch device, CPU or CUDA.}
\item{width,radius,neighbors,dropout,radius_scaling}{Named architecture options. Defaults reproduce the selected S preset. Changing them deliberately changes the preset.}
\item{feature_schema}{List with names, center, scale, units and missing='error', one per channel.}
\item{blocks,sites}{Bounded blocks or RDS paths, and spatial site/plot IDs for leakage checks. A block contains xyz, features and labels.}
\item{model}{A pointnext_s model.}
\item{training,validation,dataset}{Training/validation datasets; for save_pointnext, training is saved training configuration metadata.}
\item{epochs,max_epochs_this_run,epoch}{Total schedule horizon, per-call epoch cap, and checkpoint epoch.}
\item{lr,min_lr,weight_decay}{AdamW and cosine schedule controls.}
\item{class_weights,ignore,label_smoothing}{Optional K class weights, labels to ignore, and smoothing fraction. Unknown labels are ignored.}
\item{seed,augment}{R/torch seed and training-only augmentation. TRUE uses legacy scale/jitter; FALSE disables augmentation; list(mode="rigid_scale",yaw=TRUE,scale=c(.9,1.1)) rotates coordinates/normals consistently and scales coordinates/HAG.}
\item{checkpoint_dir,resume}{Checkpoint directory; resume path for training or logical checkpoint-state return for loading.}
\item{verbose}{Print epoch loss and validation progress.}
\item{loss,focal_gamma,lovasz_weight}{Weighted cross entropy, cross entropy plus present-class Lovasz-Softmax, or focal loss. Focal requires zero smoothing.}
\item{selection_metric}{Validation macro IoU or F1 for best-checkpoint selection.}
\item{crop_contract,spatial_votes}{Optional saved core/context spatial crop configuration and number of probability-averaged context votes. Core/context mode uses contract geometry instead of tile_size/halo/overlap.}
\item{batch_size}{Crop batch size. Training crops in a batch must have equal size. Evaluation batches equal-size chunks and flushes before a differently sized final chunk.}
\item{validation_batch_size}{Validation-only crop batch size. It may be larger than the training batch because validation does not retain gradients. It is saved in the resume contract.}
\item{xyz,features}{Double coordinate Nx3 and feature NxC matrices for prediction. For native operations these are contiguous float32 BxNx3 coordinates and BxCxN features.}
\item{probabilities}{Return/write class probabilities in class mapping order.}
\item{path,output_dir}{Checkpoint, LAS/LAZ or native DLL path, and exclusive prediction-run directory.}
\item{reader,source_id}{Function accepting chunk size, returning sequential id/xyz/features chunks or NULL; stable source fingerprint.}
\item{tile_size,halo}{Spatial XY tile and halo dimensions in coordinate units (normally meters).}
\item{point_budget,overlap}{Maximum points per crop and fractional point overlap within each tile.}
\item{read_points,memory_budget_mb}{Bounded input/output chunk size and estimated pipeline buffer budget, excluding runtime/model memory.}
\item{weighting}{Uniform averaging or center-distance weighting, clamped to .05.}
\item{optimizer,scheduler,best}{Optional optimizer and scheduler state and best validation score for checkpointing.}
\item{truth,prediction}{Original class labels for metric calculation.}
\item{feature_names}{LAS standard attributes, e.g. Intensity, Red, Green, Blue.}
\item{x,q,query}{Native support/query coordinate tensors.}
\item{n,k}{Requested FPS sample count or neighbor count.}
\item{lengths,query_lengths}{Valid prefix point counts, one per batch.}
\item{indices}{R-facing 1-based int64 indices, zero absent.}
\item{...}{Tiling controls forwarded to predict_pointnext_stream.}
}
\details{Call pointnext_native_load before model/operation use. On Windows the R wrapper uses Rtools and the separate native backend uses MSVC/NVCC via a narrow Lantern C interface. No Python is required. FPS and radius queries are exact brute-force bounded-memory baselines with deterministic documented ties. Feature gathering/interpolation preserve autograd; coordinate gradients are unsupported. LAS/LAZ output is a streamed CSV sidecar keyed by source fingerprint and original record ordinal. Restart rejects mismatched model weights and configuration. See source docs/ for full architecture, tensor contracts, installation, streaming and measured validation limitations.}
\value{Model factory: R torch module. Dataset factory: lazy dataset description. Training: model, history and epoch. Evaluation/metrics: confusion matrix, per-class metrics, macro metrics and accuracy. Prediction: labels, confidence and optional probabilities. LAS/stream prediction: output path and coverage report. Save: checkpoint path invisibly. Load: model or resumable state. Backend info/proof: diagnostic list. Native operations: tensors. LAS reader: bounded reader closure.}
\examples{
metrics <- pointnext_metrics(c("a","b"), c("a","a"), c("a","b"))
metrics$confusion
}
