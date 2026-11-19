# Side-by-side checkpoint comparison for external Forest clouds.

#' Export two Forest predictions and their disagreement to LAS/LAZ
#'
#' The result is ready for CloudCompare scalar-field inspection. It retains the
#' source attributes and adds `pred_ref`, `conf_ref`, `pred_alt`, `conf_alt`,
#' `disagree`, and `conf_delta`.
#'
#' @param path Input LAS/LAZ.
#' @param reference_model,challenger_model Loaded models or checkpoint paths.
#' @param output Output LAS/LAZ, which must differ from `path`.
#' @param work_dir Resumable work directory for both inference passes.
#' @param overwrite Replace an existing completed output.
#' @param device Torch device used when checkpoint paths are supplied.
#' @param ... Passed to [cloudweaver_predict_file()].
#' @return The comparison LAS object, invisibly.
#' @export
cloudweaver_compare_forest <- function(
    path, reference_model, challenger_model,
    output = sub("[.]la[sz]$", "_model_comparison.laz", path, ignore.case = TRUE),
    work_dir = paste0(output, "_work"), overwrite = FALSE,
    device = "cuda", ...
) {
  if (!file.exists(path)) stop("LAS/LAZ file not found: ", path)
  path <- normalizePath(path, winslash = "/", mustWork = TRUE)
  output <- normalizePath(output, winslash = "/", mustWork = FALSE)
  work_dir <- normalizePath(work_dir, winslash = "/", mustWork = FALSE)
  if (identical(normalizePath(path, winslash = "/"),
                normalizePath(output, winslash = "/", mustWork = FALSE))) {
    stop("Output must differ from source.")
  }
  if (file.exists(output) && !overwrite) stop("Output already exists: ", output)
  load_model <- function(value) {
    if (is.character(value) && length(value) == 1L) {
      cloudweaver_load_model(value, device = device)
    } else {
      value
    }
  }
  reference_model <- load_model(reference_model)
  challenger_model <- load_model(challenger_model)
  dir.create(work_dir, recursive = TRUE, showWarnings = FALSE)
  reference <- cloudweaver_predict_file(
    path, reference_model, output = NULL,
    work_dir = file.path(work_dir, "reference"), ...
  )
  challenger <- cloudweaver_predict_file(
    path, challenger_model, output = NULL,
    work_dir = file.path(work_dir, "challenger"), ...
  )
  if (nrow(reference@data) != nrow(challenger@data) ||
      !identical(reference@data[, c("X", "Y", "Z")],
                 challenger@data[, c("X", "Y", "Z")])) {
    stop("Prediction passes do not preserve identical source point order.")
  }
  result <- reference
  ref_label <- result@data$pred_label
  ref_conf <- result@data$pred_conf
  alt_label <- challenger@data$pred_label
  alt_conf <- challenger@data$pred_conf
  result <- lidR::remove_lasattribute(result, "pred_label")
  result <- lidR::remove_lasattribute(result, "pred_conf")
  result <- lidR::add_lasattribute_manual(
    result, as.integer(ref_label), "pred_ref", "Reference class", "uchar"
  )
  result <- lidR::add_lasattribute_manual(
    result, as.numeric(ref_conf), "conf_ref", "Reference confidence", "float"
  )
  result <- lidR::add_lasattribute_manual(
    result, as.integer(alt_label), "pred_alt", "Challenger class", "uchar"
  )
  result <- lidR::add_lasattribute_manual(
    result, as.numeric(alt_conf), "conf_alt", "Challenger confidence", "float"
  )
  result <- lidR::add_lasattribute_manual(
    result, as.integer(ref_label != alt_label), "disagree",
    "Reference and challenger disagree", "uchar"
  )
  result <- lidR::add_lasattribute_manual(
    result, as.numeric(alt_conf - ref_conf), "conf_delta",
    "Challenger minus reference confidence", "float"
  )
  dir.create(dirname(output), recursive = TRUE, showWarnings = FALSE)
  extension <- if (grepl("[.]laz$", output, ignore.case = TRUE)) ".laz" else ".las"
  temporary <- file.path(
    dirname(output),
    paste0(".", tools::file_path_sans_ext(basename(output)), "-",
           Sys.getpid(), "-", sample.int(.Machine$integer.max, 1L), extension)
  )
  on.exit(unlink(temporary), add = TRUE)
  .cloudweaver_write_las(result, temporary)
  if (!file.exists(temporary)) stop("Comparison writer did not create: ", temporary)
  backup <- paste0(output, ".previous")
  had_output <- file.exists(output)
  if (had_output) {
    if (file.exists(backup)) unlink(backup)
    if (!file.rename(output, backup)) stop("Could not stage existing output: ", output)
  }
  committed <- suppressWarnings(file.rename(temporary, output))
  if (!committed) {
    copied <- file.copy(temporary, output, overwrite = FALSE, copy.date = TRUE)
    source_size <- file.info(temporary)$size
    target_size <- if (file.exists(output)) file.info(output)$size else NA_real_
    committed <- isTRUE(copied) && is.finite(target_size) &&
      identical(as.numeric(source_size), as.numeric(target_size))
  }
  if (!committed) {
    if (file.exists(output)) unlink(output)
    if (had_output) file.rename(backup, output)
    stop("Comparison output commit failed; previous output was restored.")
  }
  valid_output <- tryCatch({
    check <- lidR::readLAS(output)
    nrow(check@data) == nrow(result@data) &&
      all(c("pred_ref", "conf_ref", "pred_alt", "conf_alt", "disagree",
            "conf_delta") %in% names(check@data))
  }, error = function(error) FALSE)
  if (!isTRUE(valid_output)) {
    unlink(output)
    if (had_output) file.rename(backup, output)
    stop("Comparison output validation failed; previous output was restored.")
  }
  if (had_output) unlink(backup)
  .atomic_rds(list(
    version = 1L, source = normalizePath(path, winslash = "/"),
    output = normalizePath(output, winslash = "/"), points = nrow(result@data),
    disagreement_fraction = mean(ref_label != alt_label),
    reference = .model_signature(reference_model),
    challenger = .model_signature(challenger_model)
  ), file.path(work_dir, "comparison-complete.rds"))
  invisible(result)
}
