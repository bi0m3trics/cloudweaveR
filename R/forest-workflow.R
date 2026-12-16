# End-to-end MLS/TLS preprocessing, publication, Arbor interoperability, and
# forestry summaries.

#' Apply the cloudweaveR isolated-voxel definition
#'
#' @param las A `lidR::LAS` object.
#' @param resolution Voxel width in meters.
#' @param max_neighbors Remove points whose surrounding 27 voxels contain no
#'   more than this many points, including the query point.
#' @return A filtered LAS with an IVF summary attribute.
cloudweaver_isolated_voxel_filter <- function(
    las, resolution = 0.01, max_neighbors = 1L
) {
  .cloudweaver_require_las(las)
  xyz <- as.matrix(las@data[, c("X", "Y", "Z"), with = FALSE])
  result <- .Call(
    "pn_ivf_keep", xyz, as.double(resolution), as.integer(max_neighbors),
    PACKAGE = "cloudweaveR"
  )
  if (!any(result$keep)) stop("IVF removed every point.", call. = FALSE)
  filtered <- las[result$keep]
  attr(filtered, "cloudweaver_ivf") <- list(
    version = 1L,
    enabled = TRUE,
    definition = "27-voxel neighborhood count includes query",
    resolution = resolution,
    max_neighbors = as.integer(max_neighbors),
    input_points = result$input_points,
    output_points = result$output_points,
    removed_points = result$input_points - result$output_points,
    occupied_voxels = result$occupied_voxels
  )
  filtered
}

.cloudweaver_ivf_flag <- function(ivf) {
  if (!is.logical(ivf) || length(ivf) != 1L || is.na(ivf))
    stop("ivf must be TRUE or FALSE", call. = FALSE)
  ivf
}

.cloudweaver_apply_ivf <- function(las, ivf = FALSE, resolution = .01, max_neighbors = 1L) {
  ivf <- .cloudweaver_ivf_flag(ivf)
  if (ivf) return(cloudweaver_isolated_voxel_filter(las, resolution, max_neighbors))
  .cloudweaver_require_las(las)
  n <- nrow(las@data)
  attr(las, "cloudweaver_ivf") <- list(version = 1L, enabled = FALSE,
    definition = "27-voxel neighborhood count includes query",
    resolution = resolution, max_neighbors = as.integer(max_neighbors),
    input_points = n, output_points = n, removed_points = 0L,
    occupied_voxels = NA_real_)
  las
}

.cloudweaver_validate_las_path <- function(path, expected = NULL) {
  if (!file.exists(path) || file.info(path)$size <= 0) stop("LAS publication is empty.")
  las <- lidR::readLAS(path, select = "xyz")
  if (lidR::is.empty(las) || !nrow(las@data)) stop("Published LAS has no points.")
  if (!is.null(expected) && nrow(las@data) != expected) {
    stop("Published LAS point count differs from staged output.")
  }
  list(points = nrow(las@data), bytes = unname(file.info(path)$size))
}

.cloudweaver_publish_las <- function(las, output, stage_dir, overwrite) {
  dir.create(stage_dir, recursive = TRUE, showWarnings = FALSE)
  dir.create(dirname(output), recursive = TRUE, showWarnings = FALSE)
  extension <- paste0(".", tools::file_ext(output))
  staged <- tempfile("cloudweaver-stage-", tmpdir = stage_dir, fileext = extension)
  sibling <- tempfile(".cloudweaver-publish-", tmpdir = dirname(output), fileext = extension)
  backup <- paste0(output, ".cloudweaver-backup")
  on.exit(unlink(c(staged, sibling)), add = TRUE)
  .cloudweaver_write_las(las, staged,public=TRUE)
  staged_info <- .cloudweaver_validate_las_path(staged, nrow(las@data))
  same_volume <- identical(tolower(substr(normalizePath(staged, winslash = "/"), 1, 2)),
                           tolower(substr(normalizePath(output, winslash = "/", mustWork = FALSE), 1, 2)))
  candidate <- staged
  if (!same_volume) {
    if (!file.copy(staged, sibling, overwrite = FALSE)) stop("Could not copy staged LAS beside destination.")
    copied <- .cloudweaver_validate_las_path(sibling, staged_info$points)
    if (copied$bytes != staged_info$bytes) stop("Destination-side LAS copy size mismatch.")
    candidate <- sibling
  }
  if (file.exists(output) && !overwrite) stop("Output already exists: ", output)
  had_output <- file.exists(output)
  if (had_output) {
    if (file.exists(backup)) stop("Stale publication backup exists: ", backup)
    if (!file.rename(output, backup)) stop("Could not protect existing output before publication.")
  }
  committed <- FALSE
  tryCatch({
    if (!file.rename(candidate, output)) stop("Final LAS publication rename failed.")
    .cloudweaver_validate_las_path(output, staged_info$points)
    committed <- TRUE
  }, error = function(error) {
    if (file.exists(output)) unlink(output)
    if (had_output && file.exists(backup)) file.rename(backup, output)
    stop(error)
  })
  if (committed && file.exists(backup)) unlink(backup)
  staged_info
}

#' Preprocess one MLS/TLS LAS or LAZ transactionally
#'
#' @param input,output Source and new destination paths.
#' @param spec Forest model specification.
#' @param stage_dir Caller-selected writable staging directory.
#' @param overwrite Replace a completed destination only after the replacement
#'   has been staged and validated.
#' @param threads Native/lidR worker count.
#' @param ivf Apply isolated-voxel filtering. Defaults to FALSE to retain points.
#' @return A publication and preprocessing record.
cloudweaver_preprocess_forest <- function(
    input,
    output,
    spec = cloudweaver_model_spec("forest_tls_mls"),
    stage_dir = tempdir(),
    overwrite = FALSE,
    threads = 8L,
    ivf = FALSE
) {
  if (!inherits(spec, "cloudweaver_model_spec") ||
      !identical(spec$family, "forest_tls_mls")) stop("A forest specification is required.")
  input <- normalizePath(input, winslash = "/", mustWork = TRUE)
  output <- normalizePath(output, winslash = "/", mustWork = FALSE)
  if (identical(tolower(input), tolower(output))) stop("Output must differ from input.")
  message("forest preprocessing input: ", input)
  message("forest preprocessing stage: ", normalizePath(stage_dir, winslash = "/", mustWork = FALSE))
  message("forest preprocessing destination: ", output)
  las <- .cw_read_cloud(input)
  if (lidR::is.empty(las)) stop("Input LAS is empty.")
  filter <- spec$feature_schema$preprocessing$isolated_voxel
  las <- .cloudweaver_apply_ivf(las, ivf, filter$resolution, filter$max_neighbors)
  model <- cloudweaver_build_model(spec, device = "cpu")
  prepared <- cloudweaver_features(las, model, threads = threads)
  publication <- .cloudweaver_publish_las(prepared, output, stage_dir, overwrite)
  record <- list(
    version = 1L,
    input = input,
    output = output,
    family = spec$family,
    preprocessing = spec$feature_schema$preprocessing,
    ivf = attr(las, "cloudweaver_ivf"),
    publication = publication,
    completed = TRUE,
    completed_at = format(Sys.time(), tz = "UTC", usetz = TRUE)
  )
  saveRDS(record, paste0(output, ".cloudweaver.rds"))
  record
}

#' Convert learned forest semantics into Arbor tree instances
#'
#' @param las Predicted forest LAS with `pred_label`.
#' @param params Arbor parameters.
#' @return Arbor instance-segmented LAS with learned semantic bridge fields.
cloudweaver_arbor_instances <- function(las, params = NULL) {
  .cloudweaver_require_las(las)
  if (!all(c('pred_label','hag') %in% names(las@data))) stop('Forest pred_label and hag are required.')
  if ('treeID' %in% names(las@data)) stop('treeID already exists.')
  if (any(!las$pred_label %in% 0:6) || any(!is.finite(las$hag))) stop('Invalid forest labels or HAG.')
  parameters <- .cw_inventory_params(params)
  result <- .cw_inventory_instances(las, parameters, rep(TRUE,nrow(las@data)), .5, TRUE)
  .cw_inventory_add(las,result$ids,'treeID','Wood and foliage tree; 0 none')
}

#' Summarize predicted forest instances
#'
#' @param las Forest LAS containing `treeID`, `pred_label`, and preferably HAG.
#' @param output_csv Optional tree-level CSV destination.
#' @return Tree metrics and plot-level density metadata.
cloudweaver_forest_metrics <- function(las, output_csv = NULL) {
  .cloudweaver_require_las(las)
  if (!all(c("treeID", "pred_label") %in% names(las@data))) stop("treeID and pred_label are required.")
  d <- las@data
  height <- if ("hag" %in% names(d)) d$hag else d$Z - min(d$Z)
  ids <- sort(unique(d$treeID[d$treeID > 0]))
  rows <- lapply(ids, function(id) {
    index <- which(d$treeID == id)
    trunk <- index[d$pred_label[index] == 2L & height[index] >= 1.2 & height[index] <= 1.5]
    diameter <- if (length(trunk) >= 6L) {
      center <- c(stats::median(d$X[trunk]), stats::median(d$Y[trunk]))
      2 * stats::median(sqrt((d$X[trunk] - center[[1L]])^2 + (d$Y[trunk] - center[[2L]])^2))
    } else NA_real_
    crown <- index[d$pred_label[index] == 4L]
    data.frame(
      treeID = id,
      points = length(index),
      height_m = max(height[index], na.rm = TRUE),
      crown_base_m = if (length(crown)) stats::quantile(height[crown], 0.05, na.rm = TRUE, names = FALSE) else NA_real_,
      dbh_m = diameter,
      stringsAsFactors = FALSE
    )
  })
  metrics <- if (length(rows)) do.call(rbind, rows) else data.frame(treeID=integer(),points=integer(),height_m=numeric(),crown_base_m=numeric(),dbh_m=numeric())
  area_ha <- diff(range(d$X)) * diff(range(d$Y)) / 10000
  attr(metrics, "plot_summary") <- list(
    trees = nrow(metrics), area_ha = area_ha,
    trees_per_ha = if (area_ha > 0) nrow(metrics) / area_ha else NA_real_
  )
  if (!is.null(output_csv)) utils::write.csv(metrics, output_csv, row.names = FALSE)
  metrics
}

#' Run the complete native classification workflow
#'
#' @param input One or more LAS/LAZ paths.
#' @param model Loaded model or native checkpoint path.
#' @param output_dir New workflow output directory.
#' @param device Torch device.
#' @param stage_dir Writable staging directory, preferably on fast local disk.
#' @param write_semantic Also export a classified cloud when producing forest instances.
#' @param instances Apply the Arbor instance bridge for forest checkpoints.
#' @param overwrite Replace completed outputs transactionally.
#' @param threads Native/lidR worker count.
#' @param ... Prediction controls passed to [cloudweaver_segment()].
#' @return Per-file workflow summary.
cloudweaver_process <- function(
    input,
    model,
    output_dir,
    device = "cuda",
    stage_dir = tempdir(),
    instances = FALSE,
    overwrite = FALSE,
    threads = 8L,
    ...,
    write_semantic = FALSE
) {
  if (is.character(model) && length(model) == 1L) {
    model <- cloudweaver_load_model(model, device = device)
  }
  family <- model$config$family
  if (!family %in% c("forest_tls_mls", "wui_als")) stop("Checkpoint family is missing or unsupported.")
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  stopifnot(is.logical(write_semantic),length(write_semantic)==1L,!is.na(write_semantic))
  records <- vector("list", length(input))
  for (index in seq_along(input)) {
    source <- normalizePath(input[[index]], winslash = "/", mustWork = TRUE)
    stem <- tools::file_path_sans_ext(basename(source))
    ext <- .cw_input_ext(source)
    extension <- if (ext %in% c("las","laz")) paste0(".",ext) else ".laz"
    classified <- file.path(output_dir, paste0(stem, "_classified", extension))
    work <- file.path(output_dir, paste0(stem, "_work"))
    prediction_source <- source
    # The cloudweaveR voxel path performs its own complete raw preparation once.
    # Pre-filtering here changes the IVF grid origin and candidate population.
    if (identical(family, "forest_tls_mls") &&
        !.cloudweaver_forest_voxel_contract(model$config$voxel_contract)) {
      prepared_dir <- file.path(output_dir, "prepared")
      dir.create(prepared_dir, recursive = TRUE, showWarnings = FALSE)
      prediction_source <- file.path(prepared_dir, paste0(stem, "_prepared", extension))
      record_path <- paste0(prediction_source, ".cloudweaver.rds")
      reusable <- file.exists(prediction_source) && file.exists(record_path) &&
        isTRUE(readRDS(record_path)$completed)
      if (!reusable || overwrite) {
        spec <- cloudweaver_model_spec(
          "forest_tls_mls",
          epochs = model$config$training_plan$epochs,
          seed = model$config$training_plan$seed
        )
        cloudweaver_preprocess_forest(
          source, prediction_source, spec = spec, stage_dir = stage_dir,
          overwrite = overwrite, threads = threads
        )
      }
    }
    las <- .cw_read_cloud(prediction_source)
    if (family == 'forest_tls_mls' && isTRUE(instances) && !write_semantic) classified <- NULL
    if (!is.null(classified) && file.exists(classified) && !overwrite) stop("Output exists: ", classified)
    if (!is.null(classified) && file.exists(classified) && overwrite) unlink(classified)
    segment_args <- c(
      list(las = las, model = model, output = classified, work_dir = work,
           threads = threads),
      list(...)
    )
    if (identical(family, "forest_tls_mls") &&
        is.null(model$config$voxel_contract) &&
        is.null(segment_args$voxel_size)) {
      segment_args$voxel_size <- model$config$data_contract$voxel_size
      segment_args$voxel_features <- "full"
    }
    result <- do.call(cloudweaver_segment, segment_args)
    instance_path <- NA_character_
    metrics_path <- NA_character_
    if (identical(family, "forest_tls_mls") && isTRUE(instances)) {
      result <- cloudweaver_arbor_instances(result)
      instance_path <- file.path(output_dir, paste0(stem, "_instances", extension))
      .cloudweaver_publish_las(result, instance_path, stage_dir, overwrite)
      metrics_path <- file.path(output_dir, paste0(stem, "_trees.csv"))
      cloudweaver_forest_metrics(result, metrics_path)
    }
    records[[index]] <- data.frame(
      family = family,
      input = source,
      classified = if(is.null(classified)) NA_character_ else normalizePath(classified,winslash="/"),
      instances = instance_path,
      tree_metrics = metrics_path,
      points = nrow(result@data),
      stringsAsFactors = FALSE
    )
  }
  summary <- do.call(rbind, records)
  utils::write.csv(summary, file.path(output_dir, "workflow-summary.csv"), row.names = FALSE)
  summary
}
