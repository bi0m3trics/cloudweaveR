# Native ScanSect-compatible forest geometric predictors.

#' Compute deterministic metric covariance predictors
#'
#' This is the native R/C++ implementation of the ScanSect forest feature
#' contract. Neighborhoods include the query point, use an inclusive metric
#' radius, and retain the lowest source indices when capped.
#'
#' @param xyz Numeric `N x 3` coordinates in meters.
#' @param radius Inclusive Euclidean search radius in meters.
#' @param min_neighbors Minimum neighborhood size for valid features.
#' @param max_neighbors Maximum retained neighborhood size.
#' @param threads Positive native worker count.
#' @return A numeric matrix containing verticality, linearity, planarity,
#'   sphericity, anisotropy, neighborhood size, deterministically oriented
#'   normals, and a validity flag.
#' @export
cloudweaver_forest_geometry <- function(
    xyz,
    radius = 0.10,
    min_neighbors = 8L,
    max_neighbors = 128L,
    threads = 8L
) {
  xyz <- as.matrix(xyz)
  if (!is.numeric(xyz) || ncol(xyz) != 3L || !nrow(xyz) ||
      any(!is.finite(xyz))) {
    stop("xyz must be a finite nonempty numeric N x 3 matrix.", call. = FALSE)
  }
  if (length(radius) != 1L || !is.numeric(radius) || !is.finite(radius) ||
      radius <= 0) {
    stop("radius must be one positive finite number.", call. = FALSE)
  }
  min_neighbors <- .cloudweaver_scalar_integer(
    min_neighbors, "min_neighbors"
  )
  max_neighbors <- .cloudweaver_scalar_integer(
    max_neighbors, "max_neighbors", min_neighbors
  )
  threads <- .cloudweaver_scalar_integer(threads, "threads")
  storage.mode(xyz) <- "double"
  .Call(
    "pn_metric_geometry",
    xyz,
    as.double(radius),
    min_neighbors,
    max_neighbors,
    threads,
    PACKAGE = "cloudweaverR"
  )
}

