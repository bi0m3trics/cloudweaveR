# Compatibility entry point. Stock CRAN rlas is sufficient for compact exports.
install_rlas_integration <- function(lib=.libPaths()[1],...) {
  install.packages("rlas",lib=lib,repos="https://cloud.r-project.org")
  invisible(lib)
}
if(sys.nframe()==0L)install_rlas_integration()
