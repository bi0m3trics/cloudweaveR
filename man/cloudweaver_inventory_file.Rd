\name{cloudweaver_inventory_file}
\alias{cloudweaver_inventory_file}
\title{Measure trees from a raw forest scan}
\description{Arbor assigns woody points to trees. CloudWeaver extends each woody instance into connected foliage. Height uses the highest assigned point. Crown base uses the lowest attached foliage as a proxy. Plot and edge exclusions apply to the accepted tree list.}
\usage{
cloudweaver_inventory_file(input,model,output_dir,device='cuda',
    batch_size=16L,max_points=120000000,output_format=c('laz','las'),...)
}
\arguments{
\item{input}{One input LAS or LAZ path.}
\item{model}{Forest model or native checkpoint path.}
\item{output_dir}{New or empty output directory.}
\item{device}{Torch device for the model, for example "cuda" or "cpu".}
\item{batch_size}{Number of crops processed in an inference batch.}
\item{max_points}{Maximum number of input points allowed for preprocessing.}
\item{output_format}{Attributed point-cloud format.}
\item{...}{Named controls for cloudweaver_inventory_las.}
}
\details{Trunk and branch points enter Arbor Pathfinder. Connected foliage extends fixed woody IDs. The DBH adapter fits a trunk cross-section at breast height (default 1.37 meters). QSM cylinders supply volume. Inspect the audit for excluded trees and fit warnings.}
\value{The inventory result includes paths to the attributed cloud, accepted-tree CSV and audit sidecars, plus timings. treeID identifies the combined wood and foliage instance. foliage_prob is the CloudWeaver class-4 probability.}
\examples{
\dontrun{
r <- cloudweaver_inventory_file("forest.laz", "models/forest_tls_mls/best.pt", "inventory")
read.csv(r$paths$trees)
}
}
\seealso{\code{\link{cloudweaver_arbor_parameters}}, \code{\link{cloudweaver_inventory_las}}}
