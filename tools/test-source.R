# Focused source regression suite: no trained weights or CUDA backend required.
library(cloudweaveR)
if (!requireNamespace('testthat',quietly=TRUE)) stop('Install testthat.')
testthat::test_dir('tests/testthat',reporter='summary',stop_on_failure=TRUE)
