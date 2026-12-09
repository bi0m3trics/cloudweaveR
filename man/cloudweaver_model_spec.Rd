\name{cloudweaver_model_spec}
\alias{cloudweaver_model_spec}
\title{Configure a forest or WUI training run}
\description{Select the model family, feature preset, epoch count and random seed. The feature schema must match the training blocks.}
\usage{
cloudweaver_model_spec(
    family = c("forest_tls_mls", "wui_als"),
    epochs = 100L,
    seed = 42L,
    feature_preset = NULL,
    intensity = cloudweaver_intensity_contract("uint16")
)
}
\arguments{
\item{family}{Registered acquisition/model family.}
\item{epochs}{Requested number of training epochs.}
\item{seed}{Random seed for reproducible training.}
\item{feature_preset}{Feature schema name. NULL selects the scratch-training default for the family. The released WUI checkpoint uses centered XYZ only.}
\item{intensity}{Intensity encoding contract for WUI presets that use intensity.}
}
\value{A specification containing the family, classes, features and training plan.}
\examples{
spec <- cloudweaver_model_spec("wui_als", epochs = 100, feature_preset = "geometry12")
}
\seealso{\code{\link{cloudweaver_train}}, \code{\link{cloudweaver_intensity_contract}}}
