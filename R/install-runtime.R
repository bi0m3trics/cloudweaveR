# The setup program sources this same implementation before loading torch.
cloudweaver_install_runtime <- function(source = Sys.getenv("CLOUDWEAVER_ASSET_SOURCE")) {
  impl <- new.env(parent = baseenv())
  directory <- system.file("windows", package = "cloudweaverR", mustWork = TRUE)
  sys.source(file.path(directory, "runtime.R"), envir = impl)
  impl$cloudweaver_install_runtime(directory, source)
}
