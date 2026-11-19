\name{cloudweaver_forest_geometry}
\alias{cloudweaver_forest_geometry}
\title{ScanSect-Compatible Metric Covariance Features}
\description{Compute deterministic radius-neighborhood covariance predictors
for the seven-channel forest model.}
\usage{
cloudweaver_forest_geometry(xyz, radius=.10, min_neighbors=8L,
 max_neighbors=128L, threads=8L)
}
\arguments{
\item{xyz}{Finite numeric point coordinates with three columns.}
\item{radius}{Inclusive metric radius in meters.}
\item{min_neighbors,max_neighbors}{Minimum valid support and deterministic
maximum support.}
\item{threads}{Positive native worker count.}
}
\details{The query is included. Capped neighborhoods retain the lowest source
indices, covariance uses the population denominator, and invalid neighborhoods
produce zero features.}
\value{A matrix containing verticality, linearity, anisotropy, support count,
normal components, and a validity flag.}
