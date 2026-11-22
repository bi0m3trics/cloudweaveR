\name{pointnext_dataset}
\alias{pointnext_dataset}
\title{Construct a labeled training or evaluation dataset}
\description{Each block supplies an N by 3 xyz matrix, an N by C features matrix in checkpoint channel order, and N class labels. Use at least 256 points per block. Assign entire sites to separate train and validation sets.}
\usage{
pointnext_dataset(blocks,sites,point_budget=4096L,feature_schema=NULL)
}
\arguments{
\item{blocks}{List of labeled blocks, or paths to RDS files containing individual blocks.}
\item{sites}{Character vector with one site or plot identifier per block.}
\item{point_budget}{Number of points budgeted per block.}
\item{feature_schema}{Feature names, centers, scales, units and missing-value policy matching the checkpoint.}
}
\value{A dataset descriptor containing the blocks, their site IDs, point budget and feature schema.}
\examples{
\dontrun{
block <- readRDS("training-block.rds")
d <- pointnext_dataset(list(block), sites = "plot01")
}
}
\seealso{\code{\link{cloudweaver_train}}, \code{\link{evaluate_pointnext}}}
