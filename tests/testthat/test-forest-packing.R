test_that("native forest batches match centered and normalized reference crops", {
  set.seed(824)
  xyz <- matrix(runif(33), ncol=3)
  features <- matrix(runif(55), ncol=5)
  crops <- list(c(11L, 5L, 1L, 5L), c(2L, 7L, 9L, 4L))
  center <- seq_len(5) / 10
  scale <- seq_len(5) / 2
  for (indices in list(crops, crops[1])) {
    for (channels in list(c(4L, 1L, 2L), integer())) {
      batch <- .Call("pn_pack_forest_crops", xyz, features, indices, channels,
                     center, scale, PACKAGE="cloudweaveR")
      for (i in seq_along(indices)) {
        ids <- indices[[i]]
        local <- .Call("pn_cloudweaver_center", xyz[ids,], PACKAGE="cloudweaveR")
        expected <- features[ids,]
        if (length(channels)) expected[,channels] <- local
        expected <- sweep(sweep(expected, 2, center), 2, scale, "/")
        expect_identical(batch$x[i,,], local)
        expect_identical(batch$f[i,,], t(expected))
      }
    }
  }
  expect_error(.Call("pn_pack_forest_crops", xyz, features, list(c(0L, 1L)),
                     integer(), center, scale, PACKAGE="cloudweaveR"), "point index")
})
