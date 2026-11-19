\name{cloudweaver_prepare_dales_test}
\alias{cloudweaver_prepare_dales_test}
\title{Prepare Held-Out DALES Test Crops}
\description{Create native evaluation crops from official test tiles using the
same eigenfeature and intensity contract as training. Test labels are not used
for checkpoint selection.}
\usage{
cloudweaver_prepare_dales_test(feature_dir, output_dir,
 feature_schema=cloudweaver_dales_schema("eigen13"), point_budget=4096L,
 crops_per_tile=64L, crop_radius=8, seed=2027L)
}
\arguments{
\item{feature_dir}{DALES feature directory with test entries.}
\item{output_dir}{New or contract-compatible test crop directory.}
\item{feature_schema}{Exact checkpoint feature schema.}
\item{point_budget,crops_per_tile}{Fixed crop size and samples per tile.}
\item{crop_radius}{XY crop radius in meters.}
\item{seed}{Reproducible evaluation seed.}
}
\value{A pointnext test dataset, manifest, and immutable contract.}
