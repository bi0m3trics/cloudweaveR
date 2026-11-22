library(cloudweaverR)
library(torch)
cloudweaverR:::pointnext_native_load()
spec <- cloudweaver_model_spec("wui_als", epochs = 1L, seed = 9L)
model <- cloudweaverR:::cloudweaver_build_model(spec, "cpu")
path <- tempfile(fileext = ".pt")
on.exit(unlink(c(path, paste0(path, ".bak"))), add = TRUE)
cloudweaverR:::save_pointnext(model, path, epoch = 1L)
loaded <- cloudweaverR:::load_pointnext(path, "cpu", resume = TRUE)
stopifnot(
  identical(loaded$model$config$feature_schema, spec$feature_schema),
  inherits(loaded$model$config$feature_schema, "cloudweaver_feature_schema"),
  inherits(loaded$model$config$feature_schema$intensity,
           "cloudweaver_intensity_contract")
)
cat("Checkpoint contract classes restored after torch serialization\n")
