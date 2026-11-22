\name{cloudweaver_load_model}
\alias{cloudweaver_load_model}
\title{Load a native segmentation checkpoint}
\description{Load a reusable model on the requested device. Bundled models are checked against their adjacent manifest when present.}
\usage{
cloudweaver_load_model(path,device='cuda',native_dll=NULL)
}
\arguments{
\item{path}{Path to a native checkpoint file such as best.pt.}
\item{device}{Torch device for the model, for example "cuda" or "cpu".}
\item{native_dll}{Optional explicit compiled backend path; otherwise use CLOUDWEAVER_NATIVE_DLL or a bundled Windows backend.}
}
\value{A native R torch model with class and feature information in its config.}
\examples{
\dontrun{
m <- cloudweaver_load_model("models/wui_als/best.pt")
m$config$classes
}
}
\seealso{\code{\link{segment_lidar}}, \code{\link{cloudweaver_segment}}}
