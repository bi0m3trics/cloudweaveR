\name{cloudweaver_inventory_las}
\alias{cloudweaver_inventory_las}
\title{Measure trees from a classified forest cloud}
\description{Arbor assigns woody points to trees. CloudWeaver extends each woody instance into connected foliage. Height uses the highest assigned point. Crown base uses the lowest attached foliage as a proxy. Plot and edge exclusions apply to the accepted tree list.}
\usage{
cloudweaver_inventory_las(las,arbor_params=NULL,plot_center=NULL,
    plot_radius=11.28,buffer=10,edge_buffer=buffer,dbh_height=1.37,
    min_height=2,min_dbh=.01,foliage_distance=.5,threads=8L,verbose=TRUE,
    foliage_method=c('connected','nearest'),foliage_voxel=.1,foliage_gap=.2,foliage_max_path=5)
}
\arguments{
\item{las}{Forest LAS with pred_label, pred_conf and hag.}
\item{arbor_params}{Complete or partial named native Arbor parameter list.}
\item{plot_center}{Optional c(x,y) circular plot center in projected meters.}
\item{plot_radius}{Circular plot radius in meters.}
\item{buffer}{Additional processing context outside the plot, in meters.}
\item{edge_buffer}{Stem exclusion distance inside the input convex hull.}
\item{dbh_height}{Native QSM distance along the stem from its ground root, meters.}
\item{min_height}{Minimum accepted tree height and diameter, meters.}
\item{min_dbh}{Minimum accepted tree height and diameter, meters.}
\item{foliage_distance}{Maximum direct foliage-to-assigned-wood anchor distance, meters.}
\item{threads}{Number of worker threads.}
\item{verbose}{Emit workflow messages; native Arbor progress remains enabled.}
\item{foliage_method}{Connected foliage extension, or legacy nearest-wood only.}
\item{foliage_voxel}{Foliage graph voxel width in meters.}
\item{foliage_gap}{Maximum distance between neighboring foliage representatives, from 1 to 4 voxel widths.}
\item{foliage_max_path}{Maximum accumulated foliage-to-wood path distance, meters.}
}
\details{Trunk and branch points enter Arbor Pathfinder. Connected foliage extends fixed woody IDs. The DBH adapter fits a trunk cross-section at breast height (default 1.37 meters). QSM cylinders supply volume. Inspect the audit for excluded trees and fit warnings.}
\value{A list containing the attributed LAS, accepted trees, the full audit, reconstruction results and settings. treeID identifies the combined wood and foliage instance. foliage_prob is the CloudWeaver class-4 probability.}
\examples{
\dontrun{
r <- cloudweaver_inventory_las(lidR::readLAS("forest_semantic.laz"), edge_buffer = 1)
head(r$trees)
}
}
\seealso{\code{\link{cloudweaver_arbor_parameters}}, \code{\link{cloudweaver_inventory_file}}}
