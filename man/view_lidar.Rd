\name{view_lidar}
\alias{view_lidar}
\title{Inspect a point field in the RStudio Viewer}
\description{Display a sample of points colored by a numeric LAS field. Class labels and tree IDs use categorical colors. Confidence uses a blue-to-red scale.}
\usage{
view_lidar(x, field = "pred_label", max_points = 100000L)
}
\arguments{
\item{x}{A lidR LAS object or a path to a supported point-cloud file.}
\item{field}{Numeric field to display, such as pred_label, pred_conf, hag or treeID.}
\item{max_points}{Maximum number of points to display.}
}
\note{File inputs support LAS, LAZ, TXT, PTX, PLY and PCD. PTX, PLY and PCD require CloudCompare. See the README for TXT layouts.}
\value{An interactive rgl HTML widget.}
\examples{
\dontrun{
view_lidar("plot_semantic.laz", field = "pred_conf")
}
}
\seealso{\code{\link{segment_lidar}}, \code{\link{cloudweaver_inventory_file}}}
