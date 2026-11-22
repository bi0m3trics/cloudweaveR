\name{cloudweaver_intensity_contract}
\alias{cloudweaver_intensity_contract}
\title{Declare the encoding of a lidar intensity field}
\description{Describe the source encoding for a WUI feature preset that uses intensity. Use explicit calibration bounds for reflectance or a custom range.}
\usage{
cloudweaver_intensity_contract(
    encoding = c("uint16", "uint8", "unit_interval", "reflectance", "custom_range"),
    source = "Intensity",
    bounds = NULL,
    out_of_range = c("error", "clip")
)
}
\arguments{
\item{encoding}{Declared source representation.}
\item{source}{Name of the LAS intensity field.}
\item{bounds}{Two increasing finite calibration limits, required for
reflectance and custom ranges.}
\item{out_of_range}{Whether values outside the declaration cause an error or
are clipped.}
}
\value{A serializable specification for translating the source field to the unit interval.}
\examples{
cloudweaver_intensity_contract("uint16")
}
\seealso{\code{\link{cloudweaver_model_spec}}}
