# Project-local configuration for RStudio/pkgload, which can load Imports before
# package .onLoad hooks. No downloads, installations or global profile edits.
local({
  runtime <- new.env(parent=baseenv())
  sys.source(file.path('R','startup.R'),envir=runtime)
  runtime$.cloudweaver_configure_runtime()
})
