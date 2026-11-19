\name{cloudweaver_intensity_contract}
\alias{cloudweaver_intensity_contract}
\alias{cloudweaver_standardize_intensity}
\title{Declare and Apply an Intensity Translation}
\description{Translate a documented intensity or reflectance encoding to the
model channel on the closed interval zero to one. The encoding is never
inferred from values observed in an individual file.}
\usage{
cloudweaver_intensity_contract(encoding=c("uint16", "uint8",
 "unit_interval", "reflectance", "custom_range"), source="Intensity",
 bounds=NULL, out_of_range=c("error", "clip"))
cloudweaver_standardize_intensity(values, contract)
}
\arguments{
\item{encoding}{Declared source representation.}
\item{source}{LAS field containing source values.}
\item{bounds}{Two increasing finite calibration limits, required for
reflectance and custom ranges.}
\item{out_of_range}{Whether values outside the declaration cause an error or
are clipped.}
\item{values}{Finite numeric source values.}
\item{contract}{A contract returned by \code{cloudweaver_intensity_contract}.}
}
\details{Unsigned 8-bit, unsigned 16-bit, and unit-interval encodings have
fixed bounds. Reflectance and other sensor-specific values require explicit
bounds. The contract is stored with a DALES feature schema so training and
prediction cannot silently use different translations. Source fields are
preserved for provenance.}
\value{The constructor returns a serializable contract. The translator returns
numeric values in zero to one with attributes recording clipping and declared
encoding.}
\examples{
p <- cloudweaver_intensity_contract("uint8")
cloudweaver_standardize_intensity(c(0, 128, 255), p)
}
