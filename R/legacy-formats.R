# Historical disk identifiers are isolated here so old files remain readable.
.cloudweaver_forest_inference <- function(inference) {
  if (is.character(inference$mode) && length(inference$mode)==1L &&
      grepl("^[[:alnum:]]+_knn_3d$", inference$mode) && identical(inference$version,1L))
    inference$mode <- "cloudweaver_knn_3d"
  inference
}

.cloudweaver_forest_work_path <- function(work_dir, name) {
  current <- file.path(work_dir, paste0("cloudweaver-", name))
  previous <- list.files(work_dir,full.names=TRUE)
  previous <- previous[endsWith(basename(previous),paste0("-",name))]
  if (!file.exists(current) && length(previous)==1L) previous else current
}

.cloudweaver_forest_work_config <- function(config) {
  config$inference <- .cloudweaver_forest_inference(config$inference)
  config
}

# Prepared objects retain their serialized signature for resume.
.cloudweaver_dynamic_forest_signature_mode <- function() "forest_dynamic_knn_3d"

.cloudweaver_model_manifest_format <- function(format) {
  is.character(format) && length(format) == 1L &&
    format %in% c("cloudweaveR-model-v1", "cloudweaverR-model-v1")
}
