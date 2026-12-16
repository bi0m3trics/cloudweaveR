test_that("segmentation CLI parses explicit IVF choices without changing WUI options", {
  env <- new.env(parent=baseenv())
  sys.source(test_path('..','..','examples','segment-files.R'),envir=env)
  env$segment_laz_files <- function(...)list(...)
  expect_identical(env$segment_cli('--ivf=TRUE')$ivf,TRUE)
  expect_identical(env$segment_cli('--ivf=false')$ivf,FALSE)
  expect_error(env$segment_cli('--ivf=maybe'),'--ivf must be TRUE or FALSE')
  expect_error(env$segment_cli(c('--ivf=TRUE','--ivf=FALSE')),'repeated option')
})
