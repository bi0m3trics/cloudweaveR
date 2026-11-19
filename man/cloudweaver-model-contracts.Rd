\name{cloudweaver_model_spec}
\alias{cloudweaver_model_families}
\alias{cloudweaver_model_spec}
\alias{cloudweaver_build_model}
\alias{cloudweaver_dales_schema}
\alias{cloudweaver_wui_schema}
\alias{cloudweaver_forest_schema}
\title{Native cloudweaverR Model Contracts}
\description{Define the separately versioned forest TLS/MLS and DALES ALS
PointNeXt-S feature, class, preprocessing, and training contracts.}
\usage{
cloudweaver_model_families()
cloudweaver_model_spec(family=c("forest_tls_mls", "wui_als"),
 epochs=100L, seed=42L, feature_preset=NULL,
 intensity=cloudweaver_intensity_contract("uint16"))
cloudweaver_build_model(spec, device="cuda")
cloudweaver_wui_schema(preset=c("eigen13", "intensity9"),
 neighborhood=1, cell_size=.2, origin=c(0,0,0),
 intensity=cloudweaver_intensity_contract("uint16"))
cloudweaver_forest_schema(radius=.10, min_neighbors=8L,
 max_neighbors=128L)
}
\arguments{
\item{family}{Registered acquisition/model family.}
\item{epochs,seed}{Positive epoch count and reproducible seed.}
\item{feature_preset}{DALES feature preset or the fixed forest preset.}
\item{intensity}{Explicit DALES intensity translation contract.}
\item{spec}{A model specification returned by
\code{cloudweaver_model_spec}.}
\item{device}{Torch device.}
\item{preset}{DALES predictor schema. \code{eigen13} is the default;
\code{intensity9} reproduces the legacy control.}
\item{neighborhood,cell_size,origin}{Density-balanced physical geometry
configuration in meters.}
\item{radius,min_neighbors,max_neighbors}{Deterministic forest metric
covariance configuration.}
}
\details{The DALES eigen13 schema contains local XYZ, HAG, linearity,
planarity, sphericity, anisotropy, verticality, normal XYZ, and explicitly
normalized intensity. The forest schema retains the seven ScanSect-compatible
predictors. Checkpoints must retain these contracts for inference.}
\value{A family table, feature schema, model specification, or untrained native
R torch PointNeXt-S model, according to the called function.}
