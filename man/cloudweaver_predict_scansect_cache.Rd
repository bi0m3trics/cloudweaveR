\name{cloudweaver_predict_scansect_cache}
\alias{cloudweaver_predict_scansect_cache}
\title{Replay an immutable ScanSect feature cache and crop plan}
\usage{cloudweaver_predict_scansect_cache(model, plan_dir, batch_size = 8L, output = NULL)}
\arguments{
\item{model}{Native unified seven-class eigen7 model, with unscaled inputs.}
\item{plan_dir}{Directory containing a version-1 manifest, one-based int32 crop indices, and float32 NumPy crop means. The manifest names a ScanSect voxel cache and SHA-256 hashes for all inputs.}
\item{batch_size}{Positive integer inference batch size.}
\item{output}{Optional new RDS output path. Existing files are rejected.}
}
\description{Predicts using exactly the cached ScanSect voxel coordinates, HAG, geometric features, crop indices, and float32 centering. Hash verification prevents reuse of a plan with changed cache files. No terrain or geometric features are recomputed.}
\value{Voxel labels (0 through 6), winning-class confidence, class-4 foliage probability, vote statistics, input manifest, and model signature.}
\details{This explicit replay path isolates model implementation differences from preprocessing and crop generation. It requires a frozen plan generated with ScanSect's cKDTree ordering, including coverage-completion crops. Raw-file native preprocessing remains a distinct workflow and is not asserted to be equivalent.}
