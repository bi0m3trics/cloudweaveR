\name{cloudweaver_segment}
\alias{cloudweaver_segment}
\alias{cloudweaver_features}
\alias{cloudweaver_load_model}
\alias{cloudweaver_predict_file}
\alias{cloudweaver_backend_info}
\alias{cloudweaver_bundle_model}
\alias{cloudweaver_voxel_sample}
\title{Segment Standard LAS Point Clouds with a Native R Checkpoint}
\description{Estimate the saved terrain/geometric predictors from standard LAS fields and apply streamed PointNeXt-S semantic segmentation, including the twelve-channel density-balanced shape preset. Registration is not implemented.}
\usage{
cloudweaver_backend_info()
cloudweaver_load_model(path, device="cuda", native_dll=NULL)
cloudweaver_features(las, model, threads=8L, max_points=2e7)
cloudweaver_segment(las, model, output=NULL,
 work_dir=tempfile("cloudweaverR-"), spatial_votes=3L, threads=8L,
 max_points=2e7, read_points=32768L, memory_budget_mb=256, batch_size=2L,
 voxel_size=NULL, voxel_origin=c(0,0,0), voxel_features=c("full","voxel"))
cloudweaver_voxel_sample(xyz, voxel_size=.14, origin=c(0,0,0))
cloudweaver_predict_file(path, model,
 output=sub("[.]la[sz]$", "_segmented.laz", path, ignore.case=TRUE), ...)
cloudweaver_bundle_model(checkpoint, directory)
}
\arguments{
\item{path}{Native R checkpoint for loading, or LAS/LAZ path for file prediction.}
\item{device}{R torch device, normally cuda for large clouds or cpu for tests.}
\item{native_dll}{Optional explicit compiled backend path; otherwise use CLOUDWEAVER_NATIVE_DLL or a bundled Windows backend.}
\item{las}{lidR LAS object, such as the result of lidR::readLAS().}
\item{model}{Model returned by cloudweaver_load_model(), containing the predictor and crop contracts.}
\item{threads,max_points}{Feature-computation threads and maximum points in a single preprocessed LAS object.}
\item{output}{Optional new LAS/LAZ file. Existing outputs are rejected.}
\item{work_dir}{Exclusive persistent folder for features, bounded prediction buffers and restart metadata.}
\item{spatial_votes}{Reproducible context/order samples per core; class probabilities are averaged.}
\item{read_points,memory_budget_mb,batch_size}{Reader chunk size, estimated inference-buffer budget and crop batch size. Model, LAS object and preprocessing memory are additional.}
\item{...}{Arguments forwarded to cloudweaver_segment().}
\item{checkpoint,directory}{Native checkpoint and new/empty directory for a portable model plus hash manifest.}
\item{xyz}{Nonempty numeric N by 3 coordinate matrix in meters.}
\item{voxel_size}{Optional positive cubic voxel width in meters. NULL uses the checkpoint's saved voxel contract when present, otherwise ordinary full-cloud prediction.}
\item{origin,voxel_origin}{Fixed length-three grid origin, in original coordinate units.}
\item{voxel_features}{full computes geometric features on the full cloud before retaining representatives; voxel recomputes features after sampling. Both are inference changes relative to the existing raw-cloud checkpoint.}
}
\details{Standard X, Y, Z and Intensity fields are required. Intensity must be integer 0..65535; missing predictors are errors. HAG, kNN anisotropy and PCA normals are recomputed using the checkpoint's saved version-2 preprocessing contract. The standard Intensity value supplies the optional RawIntensity model channel. Coordinates must be in meters; known geographic/nonmetric CRSs are rejected. An unspecified CRS is treated as local metric coordinates, not reprojected or guessed.

Except for the ScanSect forest path described below, the returned segmented LAS retains original coordinates, standard fields, Classification, extra dimensions and point order, with an unsigned-byte pred_label field added. Class codes come from the checkpoint. The caller's LAS is not modified. cloudweaver_features() instead returns a working feature LAS with estimated ground Classification.

For checkpoints without the ScanSect voxel contract, prediction crops use the saved core/context contract and training point budget. Inference covers all core points and averages probabilities across context votes. The disk-backed predictor avoids a whole-cloud probability matrix. The LAS input/output objects, one-object feature preprocessing and label/mapping vectors remain in host memory. max_points guards the preprocessing size; this interface is not a catalog-scale bounded-memory feature loader. The file convenience function loads one LAS object at a time. Partition larger clouds with spatial buffers before using it.

Optional voxel sampling retains the actual point nearest each fixed-origin cubic cell center, with ties resolved by original row order. Labels and confidence from each representative are propagated to all original points in that same cell. The working R result contains pred_conf, pred_direct (1 direct, 0 inherited) and pred_rep_id (original one-based representative row). Public LAS/LAZ exports omit pred_direct and pred_rep_id and retain hag with pred_label and pred_conf. A 0.14 meter 3D grid does not guarantee a horizontal density of 50 points per square meter. The existing checkpoint was trained on raw clouds; improvement from voxel inference is not assumed. See docs/voxel-prediction.md for limitations and feature conventions. The voxel sampler returns representative row indices, a one-based map into those representatives, occupancy counts and maximum mapping distance.

ScanSect forest checkpoints using source_min_xy_hag voxels take a separate native raw-input path: 1 cm IVF filtering, adaptive lowest-point CSF candidates, 10 cm ground-vertex thinning, Qhull TIN interpolation with nearest-ground fallback, and float32 HAG. Geometric predictors use localized float32 voxel representatives. Inference uses 16,384-point 3D kNN crops on the saved grid and averages all covering votes. The output contains only IVF-retained points, in source order, with estimated ground Classification, hag, pred_label, foliage_prob and pred_conf. The internal pred_rep_id indexes retained rows and is not exported. foliage_prob is the averaged CloudWeaver probability for forest class 4, mapped from voxel representatives to retained points; it is neither an Arbor likelihood nor tree-assignment confidence. pred_conf is the averaged probability of the winning semantic class. This path needs no Python or external ScanSect cache. Work directories record preprocessing version 3 to reject incompatible older caches.

Checkpoints trained with a voxel_contract automatically select their saved width, origin and feature policy. Explicit conflicting settings are rejected. The low-level predict_pointnext_las() interface expects already prepared feature data; use cloudweaver_segment() or cloudweaver_predict_file() for automatic raw-cloud preprocessing.

PointNeXt native R checkpoints retain the pointnextR-v1 serialization identifier for compatibility; this does not require installation of pointnextR. Arbitrary Python weights are unsupported. Transfer the model, this package and a compatible R torch/native runtime stack; rerun the backend proof on each target computer.}
\value{A model, feature LAS, segmented LAS, backend information or model-bundle manifest. Segmentation optionally writes output and records provenance in work_dir.}
\examples{
\dontrun{
library(lidR)
model <- cloudweaver_load_model("model/best.pt", device="cuda")
las <- readLAS("site.laz")
segmented <- cloudweaver_segment(las, model, work_dir="site-work")
writeLAS(segmented, "site_segmented.laz")
}
}
