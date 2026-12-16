native_ground <- function(name, ...) .Call(name, ..., PACKAGE = "cloudweaveR")

test_that("candidate minima follow cloudweaveR chunk ties and excluded classes", {
  p <- rbind(c(0,0,5), c(.01,0,2), c(.02,0,2), c(.03,0,2), c(1,0,4), c(0,1,3))
  a <- native_ground("pn_ground_candidates", p, rep(TRUE,6), .1, 1e6, 2L)
  expect_identical(a$rows, c(3L,5L,6L))
  a <- native_ground("pn_ground_candidates", p, c(TRUE,TRUE,FALSE,FALSE,TRUE,TRUE), .1, 1e6, 2L)
  expect_identical(a$rows, c(2L,5L,6L))
})

test_that("TIN preserves slopes and uses nearest terrain vertex outside the hull", {
  skip_if_not_installed("geometry")
  vertices <- rbind(c(0,0,1), c(1,0,3), c(0,1,4), c(1,1,6))
  triangles <- geometry::delaunayn(vertices[,1:2], options="Qt Qbb Qc Qz Q12")
  storage.mode(triangles) <- "integer"
  tin <- native_ground("pn_ground_tin", vertices, triangles)
  z <- native_ground("pn_ground_interpolate", tin, rbind(c(.2,.3),c(.7,.9),c(-1,0),c(1,1)), 2L)
  expect_equal(as.numeric(z), c(2.3,5.1,1,6), tolerance=1e-12)
  expect_equal(attr(z,"outside"), 1)
})

test_that("IVF includes all 27 adjacent cells and counts repeated points", {
  p <- rbind(c(0,0,0), c(.019,.019,.019), c(1,1,1), c(1,1,1), c(2,2,2))
  expect_identical(native_ground("pn_ivf_keep",p,.01,1L)$keep, c(TRUE,TRUE,TRUE,TRUE,FALSE))
})

test_that("optional IVF retains isolated points unless explicitly enabled", {
  skip_if_not_installed("lidR")
  las <- lidR::LAS(data.frame(X=c(rep(0,256),10),Y=c(rep(0,256),10),
    Z=rep(0,257),Intensity=seq_len(257)),check=FALSE)
  apply <- cloudweaveR:::.cloudweaver_apply_ivf
  off <- apply(las)
  expect_equal(off@data,las@data)
  expect_false(attr(off,"cloudweaver_ivf")$enabled)
  expect_equal(attr(off,"cloudweaver_ivf")$removed_points,0)
  on <- apply(las,TRUE)
  expect_equal(on$Intensity,seq_len(256))
  expect_true(attr(on,"cloudweaver_ivf")$enabled)
  expect_equal(attr(on,"cloudweaver_ivf")$removed_points,1)
  for(bad in list(NULL,NA,1,"FALSE",c(TRUE,FALSE)))
    expect_error(apply(las,bad),"ivf must be TRUE or FALSE")
  expect_error(cloudweaver_segment(las,list(config=list()),ivf=TRUE),"released forest voxel")
})

test_that("float32 boundaries and per-axis centering are explicit", {
  expect_identical(native_ground("pn_float32",c(16777217,.5)), c(16777216,.5))
  # Sequential float32 sum loses the middle 1 before the final subtraction.
  p <- cbind(c(16777216,1,-16777216),c(0,0,0),c(0,0,0))
  expect_identical(native_ground("pn_cloudweaver_center",p),p)
})
