# Explicit intensity translation contracts. Intensity is sensor-dependent, so
# cloudweaverR never infers an encoding from the observed maximum.

#' Define an explicit intensity translation
#'
#' @param encoding Input encoding. Reflectance and custom ranges require
#'   `bounds`; automatic range detection is intentionally unsupported.
#' @param source LAS field containing the input values.
#' @param bounds Two finite calibration bounds for `reflectance` or
#'   `custom_range`.
#' @param out_of_range Either fail or clip values outside the declared range.
#' @return A serializable preprocessing contract.
#' @export
cloudweaver_intensity_contract <- function(
    encoding = c("uint16", "uint8", "unit_interval", "reflectance", "custom_range"),
    source = "Intensity",
    bounds = NULL,
    out_of_range = c("error", "clip")
) {
  encoding <- match.arg(encoding)
  out_of_range <- match.arg(out_of_range)
  if (length(source) != 1L || !is.character(source) || is.na(source) ||
      !nzchar(source)) {
    stop("source must be one nonempty LAS field name.", call. = FALSE)
  }
  fixed <- switch(
    encoding,
    uint16 = c(0, 65535),
    uint8 = c(0, 255),
    unit_interval = c(0, 1),
    NULL
  )
  if (!is.null(fixed)) {
    if (!is.null(bounds)) {
      stop("bounds cannot override a fixed encoding range.", call. = FALSE)
    }
    bounds <- fixed
  }
  if (length(bounds) != 2L || !is.numeric(bounds) ||
      any(!is.finite(bounds)) || bounds[[1L]] >= bounds[[2L]]) {
    stop("bounds must contain two increasing finite calibration values.",
         call. = FALSE)
  }
  structure(
    list(
      version = 1L,
      source = source,
      encoding = encoding,
      bounds = as.double(bounds),
      transform = "clipped_linear_zero_one",
      out_of_range = out_of_range,
      output = "IntensityNormalized"
    ),
    class = c("cloudweaver_intensity_contract", "list")
  )
}

#' Translate declared intensity values to a model-safe channel
#'
#' @param values Numeric source intensity or reflectance values.
#' @param contract A value from [cloudweaver_intensity_contract()].
#' @return Numeric values on the closed interval zero to one.
#' @export
cloudweaver_standardize_intensity <- function(values, contract) {
  if (!inherits(contract, "cloudweaver_intensity_contract") ||
      !identical(contract$version, 1L) ||
      !identical(contract$transform, "clipped_linear_zero_one")) {
    stop("contract must come from cloudweaver_intensity_contract().",
         call. = FALSE)
  }
  if (!is.numeric(values) || any(!is.finite(values))) {
    stop("Intensity values must be finite numeric values.", call. = FALSE)
  }
  bounds <- contract$bounds
  outside <- values < bounds[[1L]] | values > bounds[[2L]]
  if (any(outside) && identical(contract$out_of_range, "error")) {
    stop(
      sum(outside), " intensity value(s) fall outside the declared ",
      contract$encoding, " range [", bounds[[1L]], ", ", bounds[[2L]], "].",
      call. = FALSE
    )
  }
  translated <- (pmin(bounds[[2L]], pmax(bounds[[1L]], values)) -
    bounds[[1L]]) / diff(bounds)
  attributes(translated) <- list(
    clipped = sum(outside),
    encoding = contract$encoding,
    bounds = bounds
  )
  translated
}
