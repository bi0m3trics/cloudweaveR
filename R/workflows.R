# High-level workflows shared by the registered native model families.

.cloudweaver_prepared_datasets <- function(prepared) {
  datasets <- if (is.list(prepared) && !is.null(prepared$datasets)) {
    prepared$datasets
  } else {
    prepared
  }
  if (!is.list(datasets) ||
      !inherits(datasets$train, "pointnext_dataset") ||
      !inherits(datasets$validation, "pointnext_dataset")) {
    stop(
      "prepared must contain pointnext_dataset values named train and validation.",
      call. = FALSE
    )
  }
  datasets
}

#' Train or continue a registered native PointNeXt-S model
#'
#' @param spec A model specification from [cloudweaver_model_spec()].
#' @param prepared Prepared training data containing `train` and `validation`
#'   pointnext datasets, either directly or under `prepared$datasets`.
#' @param output_dir New or matching run directory for checkpoints and records.
#' @param device Torch device.
#' @param init_checkpoint Optional native checkpoint used as initial weights.
#' @param resume Optional exact-run `latest.pt` checkpoint to resume, including
#'   optimizer and scheduler state.
#' @param ... Named overrides passed to [train_pointnext()].
#' @return The result returned by [train_pointnext()].
#' @export
cloudweaver_train <- function(
    spec,
    prepared,
    output_dir,
    device = "cuda",
    init_checkpoint = NULL,
    resume = NULL,
    ...
) {
  if (!inherits(spec, "cloudweaver_model_spec")) {
    stop("spec must be returned by cloudweaver_model_spec().", call. = FALSE)
  }
  datasets <- .cloudweaver_prepared_datasets(prepared)
  if (is.null(init_checkpoint)) {
    model <- cloudweaver_build_model(spec, device)
  } else {
    model <- load_pointnext(init_checkpoint, device = device)
    if (!identical(model$config$family, spec$family) ||
        !identical(model$config$classes, unname(spec$classes))) {
      stop("Initialization checkpoint family or classes differ from the requested specification.")
    }
    schema <- model$config$feature_schema
    spec$feature_schema <- schema
    model$config$training_plan <- spec$training
    for (split in c("train","validation")) {
      provided <- datasets[[split]]$feature_schema
      if (is.null(provided)) next
      # Historical forest manifests spell the same metric units differently.
      if (!is.null(provided$units) &&
          identical(gsub("metres","meters",provided$units,fixed=TRUE),
                    gsub("metres","meters",schema$units,fixed=TRUE))) provided$units <- schema$units
      if (!identical(provided,schema))
        stop(split," dataset feature schema differs from the initialization checkpoint. Prepare columns in checkpoint order: ",
             paste(schema$names,collapse=", "))
      datasets[[split]]$feature_schema <- schema
    }
  }

  output_dir <- normalizePath(output_dir, winslash = "/", mustWork = FALSE)
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  checkpoint_dir <- file.path(output_dir, "checkpoints")
  dir.create(checkpoint_dir, recursive = TRUE, showWarnings = FALSE)

  run_contract <- list(version = 1L, spec = spec)
  contract_path <- file.path(output_dir, "run-contract.rds")
  if (file.exists(contract_path)) {
    if (!identical(readRDS(contract_path), run_contract)) {
      stop(
        "The output directory contains a different model/training contract.",
        call. = FALSE
      )
    }
  } else {
    .atomic_rds(run_contract, contract_path)
  }

  defaults <- list(
    model = model,
    training = datasets$train,
    validation = datasets$validation,
    epochs = spec$training$epochs,
    lr = spec$training$learning_rate,
    min_lr = spec$training$minimum_learning_rate,
    weight_decay = spec$training$weight_decay,
    class_weights = if (is.list(prepared)) prepared$class_weights else NULL,
    seed = spec$training$seed,
    batch_size = spec$training$batch_size,
    loss = spec$training$loss,
    lovasz_weight = if (is.null(spec$training$lovasz_weight)) {
      1
    } else {
      spec$training$lovasz_weight
    },
    checkpoint_dir = checkpoint_dir,
    resume = resume
  )
  overrides <- list(...)
  unknown <- setdiff(names(overrides), names(formals(train_pointnext)))
  if (length(unknown)) {
    stop("Unknown training override(s): ", paste(unknown, collapse = ", "),
         call. = FALSE)
  }
  result <- do.call(train_pointnext, utils::modifyList(defaults, overrides))
  .atomic_rds(
    list(
      version = 1L,
      family = spec$family,
      epoch = result$epoch,
      best = result$best,
      completed = result$epoch >= spec$training$epochs
    ),
    file.path(output_dir, "training-status.rds")
  )
  invisible(result)
}

#' Fine-tune a native checkpoint on compatible prepared data
#'
#' @inheritParams cloudweaver_train
#' @param checkpoint Native checkpoint used to initialize the transfer run.
#' @export
cloudweaver_transfer <- function(
    checkpoint,
    spec,
    prepared,
    output_dir,
    device = "cuda",
    ...
) {
  cloudweaver_train(
    spec = spec,
    prepared = prepared,
    output_dir = output_dir,
    device = device,
    init_checkpoint = checkpoint,
    ...
  )
}

#' Predict one or more LAS/LAZ files with a native checkpoint
#'
#' @param input Character vector of LAS/LAZ files.
#' @param model A loaded native model or checkpoint path.
#' @param output_dir Directory for new LAS/LAZ files, per-file work directories,
#'   and `prediction-summary.csv`.
#' @param device Torch device used when `model` is a checkpoint path.
#' @param suffix Filename suffix inserted before `.las` or `.laz`.
#' @param ... Additional arguments passed to [cloudweaver_predict_file()].
#' @return A data frame with one record per completed file.
#' @export
cloudweaver_predict <- function(
    input,
    model,
    output_dir,
    device = "cuda",
    suffix = "_cloudweaver",
    ...
) {
  if (!is.character(input) || !length(input) || anyNA(input) ||
      any(!nzchar(input))) {
    stop("input must contain one or more LAS/LAZ paths.", call. = FALSE)
  }
  input <- vapply(
    input, normalizePath, character(1L), winslash = "/", mustWork = TRUE
  )
  .cw_input_ext(input)
  if (is.character(model) && length(model) == 1L) {
    model <- cloudweaver_load_model(model, device = device)
  }
  if (!inherits(model, "nn_module")) {
    stop("model must be a loaded torch module or native checkpoint path.",
         call. = FALSE)
  }
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  output_dir <- normalizePath(output_dir, winslash = "/", mustWork = TRUE)
  records <- vector("list", length(input))

  for (index in seq_along(input)) {
    source <- input[[index]]
    ext <- .cw_input_ext(source)
    extension <- if (ext %in% c("las","laz")) paste0(".",ext) else ".laz"
    stem <- tools::file_path_sans_ext(basename(source))
    output <- file.path(output_dir, paste0(stem, suffix, extension))
    if (file.exists(output)) {
      stop("Refusing to replace an existing prediction: ", output,
           call. = FALSE)
    }
    work_dir <- file.path(output_dir, paste0(stem, suffix, "_work"))
    started <- proc.time()[["elapsed"]]
    result <- cloudweaver_predict_file(
      source, model, output = output, work_dir = work_dir, ...
    )
    counts <- table(factor(result$pred_label, levels = model$config$classes))
    record <- data.frame(
      family = if (is.null(model$config$family)) {
        model$config$preset
      } else {
        model$config$family
      },
      input = source,
      output = normalizePath(output, winslash = "/", mustWork = TRUE),
      points = nrow(result@data),
      seconds = proc.time()[["elapsed"]] - started,
      stringsAsFactors = FALSE
    )
    for (class_index in seq_along(model$config$classes)) {
      record[[paste0("class_", model$config$classes[[class_index]])]] <-
        as.numeric(counts[[class_index]])
    }
    records[[index]] <- record
  }
  summary <- do.call(rbind, records)
  csv <- file.path(output_dir, "prediction-summary.csv")
  temporary <- paste0(csv, ".tmp")
  utils::write.csv(summary, temporary, row.names = FALSE)
  if (file.exists(csv)) {
    stop("Refusing to replace an existing prediction summary: ", csv,
         call. = FALSE)
  }
  if (!file.rename(temporary, csv)) {
    stop("Could not publish prediction summary: ", csv, call. = FALSE)
  }
  summary
}

