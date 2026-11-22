library(cloudweaverR)

if (is.loaded("pn_metric_geometry")) {
  grid <- as.matrix(expand.grid(
    x = seq(-0.08, 0.08, length.out = 5L),
    y = seq(-0.08, 0.08, length.out = 5L),
    z = 0
  ))
  features <- cloudweaverR:::cloudweaver_forest_geometry(
    grid, radius = 0.12, min_neighbors = 5L, max_neighbors = 128L,
    threads = 1L
  )
  valid <- features[, "GeometryValid"] == 1
  stopifnot(
    any(valid),
    max(abs(features[valid, "Verticality"])) < 1e-10,
    max(abs(features[valid, "Anisotropy"] - 1)) < 1e-10,
    max(abs(features[valid, "Planarity"] +
            features[valid, "Linearity"] -
            features[valid, "Anisotropy"])) < 1e-10,
    max(abs(features[valid, "Sphericity"] +
            features[valid, "Anisotropy"] - 1)) < 1e-10,
    all(features[valid, "Nz"] >= 0),
    all(features[, "NeighborCount"] <= 128)
  )

  capped <- cloudweaverR:::cloudweaver_forest_geometry(
    grid, radius = 1, min_neighbors = 3L, max_neighbors = 8L, threads = 1L
  )
  stopifnot(all(capped[, "NeighborCount"] == 8L))
}

forest7 <- cloudweaverR:::cloudweaver_forest_schema(preset = "eigen7")
forest12 <- cloudweaverR:::cloudweaver_forest_schema(preset = "eigen12")
stopifnot(
  length(forest7$names) == 7L,
  length(forest12$names) == 12L,
  identical(
    forest12$names,
    c("X", "Y", "Z", "hag", "Verticality", "Linearity", "Planarity",
      "Sphericity", "Anisotropy", "Nx", "Ny", "Nz")
  )
)

