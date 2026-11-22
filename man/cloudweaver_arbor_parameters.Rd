\name{cloudweaver_arbor_parameters}
\alias{cloudweaver_arbor_parameters}
\title{Inspect and adjust forest inventory parameters}
\description{Get the stock Arbor settings plus the CloudWeaver diameter-fitting controls. Distances are in meters. The RANSAC tolerance governs the DBH cross-section fit. Arbor uses its own fitting settings for QSM volume.}
\usage{
cloudweaver_arbor_parameters()
}
\value{A nested parameter list accepted by the inventory functions.}
\examples{
\dontrun{
p <- cloudweaver_arbor_parameters()
p$qsm$ransac_tolerance <- 0.015
}
}
\seealso{\code{\link{cloudweaver_inventory_file}}, \code{\link{cloudweaver_inventory_las}}}
