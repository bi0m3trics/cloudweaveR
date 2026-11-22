# Public model and data contracts for the two supported PointNeXt-S families.

.cloudweaver_scalar_integer <- function(value, name, minimum = 1L) {
  if (length(value) != 1L || !is.numeric(value) || !is.finite(value) ||
      value != as.integer(value) || value < minimum) {
    stop(name, " must be one integer >= ", minimum, ".", call. = FALSE)
  }
  as.integer(value)
}

# torch serialization preserves list contents but not R S3 class attributes.
# Restore only the package's validated contract classes after deserialization;
# never infer values or modify the saved fields.
.cloudweaver_restore_schema_classes <- function(schema) {
  if (!is.list(schema) || !all(c("names", "center", "scale", "units",
                                "missing", "coordinate_channels") %in% names(schema))) {
    stop("Checkpoint contains an invalid feature schema.", call. = FALSE)
  }
  if (!is.null(schema$intensity)) {
    intensity <- schema$intensity
    if (!is.list(intensity) ||
        !all(c("encoding", "source", "bounds", "out_of_range") %in% names(intensity))) {
      stop("Checkpoint contains an invalid intensity contract.", call. = FALSE)
    }
    class(intensity) <- c("cloudweaver_intensity_contract", "list")
    schema$intensity <- intensity
  }
  class(schema) <- c("cloudweaver_feature_schema", "list")
  schema
}

#' List the supported cloudweaverR model families
#'
#' @return A data frame describing the production model families.
#' @export
cloudweaver_model_families <- function() {
  data.frame(
    family = c("forest_tls_mls", "wui_als"),
    acquisition = c("TLS/MLS", "ALS"),
    classes = c(7L, 8L),
    predictors = c(7L, 13L),
    description = c(
      "Forest semantic classes migrated from ScanSect",
      "Wildland-urban interface ALS semantics; trained on DALES"
    ),
    stringsAsFactors = FALSE
  )
}

#' DALES ALS predictor schemas
#'
#' @param preset `"eigen13"` uses intensity, normals, and five covariance-shape
#'   predictors. `"intensity9"` retains the earlier nine-channel control.
#' @param neighborhood Side length in meters for the density-balanced cube.
#' @param cell_size Weighting-cell size in meters.
#' @param origin Three-value grid origin.
#' @param intensity Explicit input encoding and calibration from
#'   [cloudweaver_intensity_contract()]. No range is inferred from a tile.
#' @return A checkpoint-ready DALES feature schema.
cloudweaver_wui_schema <- function(
    preset = c("eigen13", "intensity9", "geometry12"),
    neighborhood = 1,
    cell_size = 0.2,
    origin = c(0, 0, 0),
    intensity = cloudweaver_intensity_contract("uint16")
) {
  preset <- match.arg(preset)
  if (identical(preset, "intensity9")) {
    if (!identical(intensity, cloudweaver_intensity_contract("uint16"))) {
      stop("The legacy intensity9 preset has a fixed uint16 contract.",
           call. = FALSE)
    }
    schema <- pointnext_dales_schema(include_intensity = TRUE)
    schema$feature_preset <- preset
    return(structure(
      schema, class = c("cloudweaver_feature_schema", "list")
    ))
  }
  base <- pointnext_shape_schema(
    neighborhood = neighborhood, cell_size = cell_size, origin = origin
  )
  schema <- list(
    names = c(
      "X", "Y", "Z", "hag", "Linearity", "Planarity", "Sphericity",
      "Anisotropy", "Verticality", "Nx", "Ny", "Nz",
      "IntensityNormalized"
    ),
    center = rep(0, 13L),
    scale = c(3, 3, 3, 30, rep(1, 9L)),
    units = c(
      rep("local m", 3L), "m", rep("unitless", 5L),
      rep("unit vector", 3L), "declared intensity translated to [0,1]"
    ),
    missing = "error",
    coordinate_channels = 1:3,
    geometry = base$geometry,
    intensity = intensity,
    feature_preset = preset
  )
  if (identical(preset, "geometry12")) {
    keep <- schema$names != "IntensityNormalized"
    for (field in c("names", "center", "scale", "units")) schema[[field]] <- schema[[field]][keep]
    schema$intensity <- NULL
  }
  structure(schema, class = c("cloudweaver_feature_schema", "list"))
}

#' ScanSect-compatible native forest predictor schema
#'
#' @param radius Metric covariance-neighborhood radius in meters.
#' @param min_neighbors Minimum points required for valid eigenfeatures.
#' @param max_neighbors Deterministic maximum neighborhood size.
#' @param preset `"eigen7"` reproduces the frozen ScanSect predictors;
#'   `"eigen12"` adds planarity, sphericity, and oriented normals.
#' @return A schema list suitable for a native PointNeXt-S checkpoint.
cloudweaver_forest_schema <- function(
    radius = 0.10,
    min_neighbors = 8L,
    max_neighbors = 128L,
    preset = c("eigen7", "eigen12")
) {
  preset <- match.arg(preset)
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
  feature_names <- if (identical(preset, "eigen7")) {
    c("X", "Y", "Z", "hag", "Verticality", "Linearity", "Anisotropy")
  } else {
    c(
      "X", "Y", "Z", "hag", "Verticality", "Linearity", "Planarity",
      "Sphericity", "Anisotropy", "Nx", "Ny", "Nz"
    )
  }
  structure(
    list(
      names = feature_names,
      center = rep(0, length(feature_names)),
      scale = rep(1, length(feature_names)),
      units = c(
        rep("local meters", 3L), "meters",
        rep("unitless", if (identical(preset, "eigen12")) 5L else 3L),
        if (identical(preset, "eigen12")) rep("unit vector", 3L) else character()
      ),
      missing = "error",
      coordinate_channels = 1:3,
      geometry = list(
        method = "metric_covariance",
        version = 1L,
        radius = as.numeric(radius),
        min_neighbors = min_neighbors,
        max_neighbors = max_neighbors,
        include_query = TRUE,
        deterministic_cap = "lowest_source_index",
        covariance = "population",
        verticality = "one_minus_abs_nz",
        insufficient = "zero"
      ),
      feature_preset = preset
    ),
    class = c("cloudweaver_feature_schema", "list")
  )
}

#' Define a cloudweaverR training/model contract
#'
#' @param family Either `forest_tls_mls` or `wui_als`.
#' @param epochs Planned training epochs. The initial qualification default is
#'   100 for each family.
#' @param seed Reproducible split and training seed.
#' @param feature_preset DALES defaults to `"eigen13"`; `"intensity9"` is the
#'   fixed legacy baseline. Forest uses `"eigen7"`.
#' @param intensity Explicit DALES intensity translation contract. It is
#'   embedded in the model specification and checkpoint.
#' @return A validated immutable-style model specification.
#' @export
cloudweaver_model_spec <- function(
    family = c("forest_tls_mls", "wui_als"),
    epochs = 100L,
    seed = 42L,
    feature_preset = NULL,
    intensity = cloudweaver_intensity_contract("uint16")
) {
  if(length(family)==1L && identical(family,"dales_als")) family<-"wui_als"
  family <- match.arg(family)
  epochs <- .cloudweaver_scalar_integer(epochs, "epochs")
  seed <- .cloudweaver_scalar_integer(seed, "seed", 0L)

  if (identical(family, "forest_tls_mls")) {
    if (is.null(feature_preset)) feature_preset <- "eigen7"
    feature_preset <- match.arg(feature_preset, c("eigen7", "eigen12"))
    classes <- stats::setNames(
      0:6,
      c(
        "ground", "low_vegetation", "tree_trunk", "tree_branches",
        "tree_foliage", "coarse_woody_debris", "misc_other"
      )
    )
    schema <- cloudweaver_forest_schema(preset = feature_preset)
    schema$preprocessing <- list(
      version = 1L,
      family = "forest_tls_mls",
      isolated_voxel = list(resolution = 0.01, max_neighbors = 1L),
      ground_method = "csf",
      ground_args = list(
        sloop_smooth = FALSE,
        class_threshold = 0.20,
        cloth_resolution = 0.10,
        rigidness = 1L,
        iterations = 500L,
        time_step = 0.65
      ),
      hag_method = "tin",
      tin_resolution = 0.10,
      below_ground_tolerance = 0.15,
      clamp_hag = TRUE,
      voxel_size = 0.04
    )
    data_contract <- list(
      sources = c("ForestSemantic", "SegmentedForests"),
      acquisition = c("TLS", "MLS"),
      voxel_size = 0.04,
      spatial_cell_size = 8.0,
      point_budget = 16384L,
      split_unit = "source_and_spatial_cell",
      label_field = "label"
    )
    training <- list(
      epochs = epochs,
      batch_size = 8L,
      learning_rate = 0.0025,
      minimum_learning_rate = 1e-5,
      weight_decay = 1e-4,
      train_crops_per_epoch = 512L,
      validation_crops_per_cell = 8L,
      loss = "ce_lovasz",
      lovasz_weight = 0.5,
      seed = seed
    )
    model <- list(radius = 0.10, radius_scaling = 2, neighbors = 32L)
  } else {
    if (is.null(feature_preset)) feature_preset <- "eigen13"
    feature_preset <- match.arg(feature_preset, c("eigen13", "intensity9", "geometry12"))
    classes <- stats::setNames(
      1:8,
      c(
        "ground", "vegetation", "cars", "trucks", "power_lines",
        "fences", "poles", "buildings"
      )
    )
    schema <- cloudweaver_wui_schema(feature_preset, intensity = intensity)
    schema$preprocessing <- list(
      version = 2L,
      family = "wui_als",
      ground_method = "csf",
      ground_args = list(
        sloop_smooth = FALSE,
        class_threshold = 0.5,
        cloth_resolution = 1,
        rigidness = 2L,
        iterations = 500L
      ),
      hag_method = "raster_tin",
      terrain_resolution = 0.5,
      ground_grid = 1,
      hag_k = 8L,
      hag_rmax = 200,
      k = 20L
    )
    data_contract <- list(
      sources = "DALES Objects",
      acquisition = "ALS",
      point_budget = 4096L,
      split_unit = "source_tile",
      label_field = "SemClass",
      instance_field = "InsClass"
    )
    training <- list(
      epochs = epochs,
      batch_size = 2L,
      learning_rate = 0.01,
      minimum_learning_rate = 1e-5,
      weight_decay = 1e-4,
      loss = "ce_lovasz",
      seed = seed
    )
    model <- list(radius = 3.0, radius_scaling = 1, neighbors = 32L)
  }

  structure(
    list(
      version = 1L,
      family = family,
      architecture = "PointNeXt-S",
      runtime = "R torch + LibTorch + cloudweaverR C++/CUDA",
      python_required = FALSE,
      classes = classes,
      feature_preset = feature_preset,
      feature_schema = schema,
      data = data_contract,
      model = model,
      training = training
    ),
    class = c("cloudweaver_model_spec", "list")
  )
}

#' Build an untrained native model from a registered specification
#'
#' @param spec A value returned by [cloudweaver_model_spec()].
#' @param device Torch device, normally `"cuda"`.
#' @return An untrained native R torch PointNeXt-S module.
cloudweaver_build_model <- function(spec, device = "cuda") {
  if (!inherits(spec, "cloudweaver_model_spec")) {
    stop("spec must be returned by cloudweaver_model_spec().", call. = FALSE)
  }
  schema <- spec$feature_schema
  model <- pointnext_s(
    in_channels = length(schema$names),
    classes = unname(spec$classes),
    device = device,
    radius = spec$model$radius,
    radius_scaling = spec$model$radius_scaling,
    neighbors = spec$model$neighbors,
    feature_schema = schema
  )
  model$config$family <- spec$family
  model$config$data_contract <- spec$data
  model$config$training_plan <- spec$training
  model$config$preset <- paste0("pointnext-s-", spec$family)
  model$config$crop_point_budget <- as.integer(spec$data$point_budget)
  model$config$crop_contract <- if (identical(spec$family, "forest_tls_mls")) {
    list(
      version = 1L, mode = "core_context", core_size = 8,
      crop_radius = 8, core_budget = 8192L,
      context_pool_size = 65536L, seed = spec$training$seed
    )
  } else {
    list(
      version = 1L, mode = "core_context", core_size = 8,
      crop_radius = 8, core_budget = 2048L,
      context_pool_size = 16384L, seed = spec$training$seed,
      context_cell_size = 0.2
    )
  }
  if (identical(spec$family, "forest_tls_mls")) {
    model$config$voxel_contract <- list(
      version = 1L,
      size = as.double(spec$data$voxel_size),
      origin = c(0, 0, 0),
      features = "full",
      representative = "nearest_center",
      ties = "first_original_row"
    )
  }
  model
}

