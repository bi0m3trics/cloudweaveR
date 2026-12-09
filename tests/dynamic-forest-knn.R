library(cloudweaveR)

if (is.loaded("pn_forest_knn_index")) {
  xyz <- rbind(
    c(0, 0, 0), c(1, 0, 0), c(0, 2, 0), c(0, 0, 3), c(8, 8, 8)
  )
  index <- .Call("pn_forest_knn_index", xyz, PACKAGE = "cloudweaveR")
  by_row <- .Call(
    "pn_forest_knn_query", index, 1L, 4L, PACKAGE = "cloudweaveR"
  )
  by_xyz <- .Call(
    "pn_forest_knn_query_xyz", index, c(0, 0, 0), 4L,
    PACKAGE = "cloudweaveR"
  )
  stopifnot(
    identical(by_row, 1:4),
    identical(by_xyz, 1:4),
    identical(
      .Call("pn_forest_knn_query", index, 5L, 2L,
            PACKAGE = "cloudweaveR"),
      c(5L, 4L)
    ),
    identical(
      .Call(
        "pn_cloudweaver_voxel_lookup", c(0.1, 1.1), c(0.1, 1.1),
        c(0.1, 1.1), c(0, 7), c(0, 0, 0), c(2, 2, 2), 1,
        PACKAGE = "cloudweaveR"
      ),
      1:2
    )
  )
}

cat("Persistent exact 3-D forest kNN queries passed\n")
