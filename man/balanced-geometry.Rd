\name{pointnext_geometry_balanced}
\alias{pointnext_geometry_balanced}
\alias{pointnext_shape_schema}
\title{Density-Balanced Geometry on Full-Resolution Point Clouds}
\description{Compute weighted covariance shape ratios and normals in fixed physical cubes, retaining every input and query point.}
\usage{
pointnext_geometry_balanced(xyz, queries=xyz, neighborhood=1,
 cell_size=.2, origin=c(0,0,0), threads=8L)
pointnext_shape_schema(neighborhood=1, cell_size=.2, origin=c(0,0,0))
}
\arguments{
\item{xyz,queries}{Nonempty numeric matrices with three columns, in meters. Queries default to every source point.}
\item{neighborhood}{Cube side length or three box dimensions in meters; 1 means a centered 1 by 1 by 1 meter cube, not a 1 meter radius. Boundaries are inclusive.}
\item{cell_size,origin}{Weighting-grid cell width in meters and fixed global grid origin. Cells control contributions and do not remove points.}
\item{threads}{Positive integer CPU worker count. The downstream network can use CUDA.}
}
\details{Within each query box, points in the same weighting cell each receive weight one divided by the number of that cell's points inside the box. Thus each occupied cell has total weight one, including partial boundary cells. Covariance is centered at the weighted mean and normalized by total weight. Query-relative double coordinates avoid cancellation with projected coordinates. For eigenvalues lambda1 >= lambda2 >= lambda3, linearity=(lambda1-lambda2)/lambda1, planarity=(lambda2-lambda3)/lambda1, sphericity=lambda3/lambda1, anisotropy=(lambda1-lambda3)/lambda1. Consequently anisotropy=linearity+planarity=1-sphericity for valid neighborhoods; these are correlated predictors, not four independent signals.

At least three points in three occupied cells and positive leading variance are required. Invalid shape features are zero with GeometryValid=0. Normals are the least-variance eigenvector with positive Z and canonical horizontal sign; nonunique normals are zero with NormalValid=0. Flags and support counts are auxiliary data, not extra model predictors. Equal-cell replication preserves features up to numerical precision. Thinning can change occupied cells and within-cell geometry; density invariance is not guaranteed.

The twelve-channel schema retains the nine original XYZ/HAG/anisotropy/normal/intensity channels and appends linearity, planarity and sphericity. The same geometry contract must be used at training and prediction. Fixed 3 meter network grouping is configured separately.}
\value{A matrix with Linearity, Planarity, Sphericity, Anisotropy, Nx, Ny, Nz, NeighborCount, OccupiedCells, GeometryValid and NormalValid, or a twelve-channel feature schema.}
\examples{
xy <- as.matrix(expand.grid(x=seq(0,1,.1), y=seq(0,1,.1)))
g <- pointnext_geometry_balanced(cbind(xy,0), threads=1)
range(g[,"Sphericity"])
}
