library(cloudweaverR)

if (all(vapply(c("lidR", "data.table"), requireNamespace, logical(1L), quietly = TRUE))) {
  set.seed(9)
  cluster <- data.frame(
    X = c(runif(300, 0, 0.02), 10),
    Y = c(runif(300, 0, 0.02), 10),
    Z = c(runif(300, 0, 0.02), 10),
    Intensity = as.integer(seq_len(301))
  )
  las <- lidR::LAS(cluster, check = FALSE)
  filtered <- cloudweaverR:::cloudweaver_isolated_voxel_filter(
    las, resolution = 0.01, max_neighbors = 1L
  )
  stopifnot(
    nrow(filtered@data) == 300L,
    identical(as.integer(filtered$Intensity), 1:300),
    attr(filtered, "cloudweaver_ivf")$removed_points == 1
  )
  cat("Native 27-voxel isolated-point contract passed\n")
}
