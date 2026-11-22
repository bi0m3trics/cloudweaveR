library(cloudweaverR)

families <- cloudweaver_model_families()
stopifnot(
  identical(families$family, c("forest_tls_mls", "wui_als")),
  identical(families$classes, c(7L, 8L)),
  identical(families$predictors, c(7L, 13L))
)

forest <- cloudweaver_model_spec("forest_tls_mls", epochs = 100L, seed = 43L)
stopifnot(
  identical(unname(forest$classes), 0:6),
  identical(
    forest$feature_schema$names,
    c("X", "Y", "Z", "hag", "Verticality", "Linearity", "Anisotropy")
  ),
  identical(forest$data$acquisition, c("TLS", "MLS")),
  identical(forest$data$voxel_size, 0.04),
  identical(forest$data$point_budget, 16384L),
  identical(forest$training$epochs, 100L),
  identical(forest$training$seed, 43L),
  identical(forest$python_required, FALSE)
)

dales <- cloudweaver_model_spec("wui_als", epochs = 100L, seed = 2026L)
stopifnot(
  identical(unname(dales$classes), 1:8),
  identical(dales$data$acquisition, "ALS"),
  identical(dales$data$point_budget, 4096L),
  identical(dales$feature_preset, "eigen13"),
  identical(length(dales$feature_schema$names), 13L),
  all(c(
    "Linearity", "Planarity", "Sphericity", "Anisotropy", "Verticality",
    "IntensityNormalized"
  ) %in% dales$feature_schema$names),
  identical(dales$training$epochs, 100L),
  identical(dales$python_required, FALSE)
)

u8 <- cloudweaver_intensity_contract("uint8")
stopifnot(identical(
  as.numeric(cloudweaverR:::cloudweaver_standardize_intensity(c(0, 127.5, 255), u8)),
  c(0, 0.5, 1)
))
reflectance <- cloudweaver_intensity_contract(
  "reflectance", source = "Reflectance", bounds = c(-30, 10),
  out_of_range = "clip"
)
translated <- cloudweaverR:::cloudweaver_standardize_intensity(c(-40, -30, -10, 10, 20), reflectance)
stopifnot(
  identical(as.numeric(translated), c(0, 0, 0.5, 1, 1)),
  identical(attr(translated, "clipped"), 2L),
  inherits(
    try(cloudweaverR:::cloudweaver_standardize_intensity(256, u8), silent = TRUE),
    "try-error"
  )
)

dales_u8 <- cloudweaver_model_spec(
  "wui_als", intensity = cloudweaver_intensity_contract("uint8")
)
stopifnot(
  identical(dales_u8$feature_schema$intensity$encoding, "uint8"),
  identical(dales_u8$feature_schema$names, dales$feature_schema$names)
)

dales_control <- cloudweaver_model_spec(
  "wui_als", feature_preset = "intensity9"
)
stopifnot(
  identical(dales_control$feature_preset, "intensity9"),
  identical(length(dales_control$feature_schema$names), 9L)
)

for (bad in list(0, -1, 1.5, NA, Inf)) {
  stopifnot(inherits(
    try(cloudweaver_model_spec("forest_tls_mls", epochs = bad), silent = TRUE),
    "try-error"
  ))
}

stopifnot(inherits(
  try(cloudweaverR:::cloudweaver_forest_schema(max_neighbors = 4L), silent = TRUE),
  "try-error"
))

