#!/usr/bin/env Rscript

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 2L || length(args) > 5L) {
  stop("Usage: forest-method-screen.R CACHE_DIR OUTPUT_DIR [EPOCHS] [PRESET] [SAMPLER]")
}
cache_dir <- normalizePath(args[[1L]], winslash = "/", mustWork = TRUE)
output_dir <- normalizePath(args[[2L]], winslash = "/", mustWork = FALSE)
screen_epochs <- if (length(args) >= 3L) as.integer(args[[3L]]) else 30L
if (is.na(screen_epochs) || screen_epochs < 1L || screen_epochs > 100L) {
  stop("EPOCHS must be 1..100")
}
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

suppressPackageStartupMessages(library(cloudweaverR))
suppressPackageStartupMessages(library(torch))
cloudweaverR:::pointnext_native_load()
torch_set_num_threads(4L)

seed <- 43L
feature_presets <- if (length(args) >= 4L) args[[4L]] else c("eigen7", "eigen12")
samplers <- if (length(args) >= 5L) args[[5L]] else c("reference", "hybrid")
if (any(!feature_presets %in% c("eigen7", "eigen12")) ||
    any(!samplers %in% c("reference", "hybrid"))) {
  stop("Optional PRESET/SAMPLER filters are invalid.")
}
fold_count <- 3L
schedule_horizon <- 100L

history_table <- function(checkpoint_dir) {
  files <- list.files(
    checkpoint_dir, "^history-from-[0-9]+[.]rds$", full.names = TRUE
  )
  values <- unlist(lapply(files, readRDS), recursive = FALSE)
  if (!length(values)) return(data.frame())
  result <- do.call(rbind, lapply(values, function(value) data.frame(
    epoch = value$epoch, loss = value$loss,
    validation_IoU = unname(value$metrics$macro[["IoU"]]),
    validation_F1 = unname(value$metrics$macro[["F1"]]),
    validation_accuracy = value$metrics$accuracy,
    seconds = value$seconds, gpu_peak_bytes = value$gpu_peak_bytes,
    updates = value$updates, bank = value$bank
  )))
  result[!duplicated(result$epoch, fromLast = TRUE), ][order(result$epoch), ]
}

fold_rows <- list()
epoch_rows <- list()
for (preset in feature_presets) {
  prepared_dir <- file.path(output_dir, "prepared", preset)
  prepared_path <- file.path(prepared_dir, "datasets.rds")
  if (file.exists(prepared_path)) {
    prepared <- readRDS(prepared_path)
  } else {
    prepared <- cloudweaverR:::cloudweaver_prepare_forest_cv(
      cache_dir, prepared_dir, feature_preset = preset, folds = fold_count,
      point_budget = 16384L, crops_per_cell = 8L,
      rare_crops_per_cell = 4L, context_radius = 8, core_radius = 2,
      hybrid_rare_fraction = .30, rare_classes = c(2L, 3L, 5L),
      banks = 3L, threads = 8L, seed = seed
    )
  }
  for (fold_index in seq_len(fold_count)) {
    fold <- prepared$folds[[fold_index]]
    if (length(intersect(fold$training_plots, fold$validation_plots))) {
      stop("Plot leakage in fold ", fold_index)
    }
    spec <- cloudweaver_model_spec(
      "forest_tls_mls", epochs = schedule_horizon, seed = seed,
      feature_preset = preset
    )
    spec$feature_schema <- fold$reference$feature_schema
    initial_dir <- file.path(output_dir, "initial", preset, paste0("fold-", fold_index))
    dir.create(initial_dir, recursive = TRUE, showWarnings = FALSE)
    initial_path <- file.path(initial_dir, "initial.pt")
    if (!file.exists(initial_path)) {
      set.seed(seed + fold_index)
      torch_manual_seed(seed + fold_index)
      initial <- cloudweaverR:::cloudweaver_build_model(spec, device = "cuda")
      cloudweaverR:::save_pointnext(initial, initial_path)
      rm(initial)
      gc()
    }
    initial_hash <- digest::digest(file = initial_path, algo = "sha256")
    for (sampler in samplers) {
      run_dir <- file.path(
        output_dir, "runs", paste(preset, sampler, paste0("fold", fold_index), sep = "-")
      )
      checkpoint_dir <- file.path(run_dir, "checkpoints")
      dir.create(checkpoint_dir, recursive = TRUE, showWarnings = FALSE)
      training <- fold[[sampler]]
      latest_path <- file.path(checkpoint_dir, "latest.pt")
      completed <- if (file.exists(latest_path)) {
        state <- torch_load(latest_path, device = "cpu")
        value <- as.integer(state$epoch)
        rm(state)
        value
      } else 0L
      message(preset, "/", sampler, "/fold", fold_index,
              ": ", completed, "/", screen_epochs)
      if (completed < screen_epochs) {
        model <- cloudweaverR:::load_pointnext(initial_path, device = "cuda")
        cloudweaverR:::train_pointnext(
          model, training, fold$validation,
          epochs = schedule_horizon, lr = spec$training$learning_rate,
          min_lr = spec$training$minimum_learning_rate,
          weight_decay = spec$training$weight_decay,
          class_weights = fold$class_weights, label_smoothing = .2,
          seed = seed + fold_index, augment = TRUE,
          checkpoint_dir = checkpoint_dir,
          resume = if (completed) latest_path else NULL,
          max_epochs_this_run = screen_epochs - completed,
          batch_size = spec$training$batch_size,
          validation_batch_size = spec$training$batch_size,
          verbose = TRUE, loss = spec$training$loss,
          lovasz_weight = spec$training$lovasz_weight,
          selection_metric = "IoU"
        )
        rm(model)
        gc()
      }
      history <- history_table(checkpoint_dir)
      if (!nrow(history) || max(history$epoch) != screen_epochs) {
        stop("Incomplete run: ", preset, "/", sampler, "/fold", fold_index)
      }
      best_path <- file.path(checkpoint_dir, "best.pt")
      state <- torch_load(best_path, device = "cpu")
      best_epoch <- as.integer(state$epoch)
      rm(state)
      model <- cloudweaverR:::load_pointnext(best_path, device = "cuda")
      metrics <- evaluate_pointnext(
        model, fold$validation, batch_size = spec$training$batch_size
      )
      rm(model)
      gc()
      saveRDS(metrics, file.path(run_dir, "validation-metrics.rds"))
      utils::write.csv(
        metrics$per_class, file.path(run_dir, "validation-per-class.csv"),
        row.names = FALSE
      )
      history$feature_preset <- preset
      history$sampler <- sampler
      history$fold <- fold_index
      epoch_rows[[length(epoch_rows) + 1L]] <- history
      fold_rows[[length(fold_rows) + 1L]] <- data.frame(
        feature_preset = preset, sampler = sampler, fold = fold_index,
        initial_sha256 = initial_hash, epochs = screen_epochs,
        best_epoch = best_epoch, validation_accuracy = metrics$accuracy,
        validation_F1 = unname(metrics$macro[["F1"]]),
        validation_IoU = unname(metrics$macro[["IoU"]]),
        final_IoU = history$validation_IoU[history$epoch == screen_epochs],
        seconds = sum(history$seconds),
        gpu_peak_bytes = max(history$gpu_peak_bytes, na.rm = TRUE),
        checkpoint = normalizePath(best_path, winslash = "/"),
        stringsAsFactors = FALSE
      )
      utils::write.csv(
        do.call(rbind, fold_rows),
        file.path(output_dir, paste0("fold-summary-", screen_epochs, ".csv")),
        row.names = FALSE
      )
      utils::write.csv(
        do.call(rbind, epoch_rows), file.path(output_dir, "epoch-history.csv"),
        row.names = FALSE
      )
    }
  }
}

fold_summary <- do.call(rbind, fold_rows)
aggregate_summary <- do.call(rbind, lapply(
  split(fold_summary, list(fold_summary$feature_preset, fold_summary$sampler)),
  function(value) data.frame(
    feature_preset = value$feature_preset[[1L]],
    sampler = value$sampler[[1L]], folds = nrow(value),
    mean_accuracy = mean(value$validation_accuracy),
    sd_accuracy = stats::sd(value$validation_accuracy),
    mean_F1 = mean(value$validation_F1), sd_F1 = stats::sd(value$validation_F1),
    mean_IoU = mean(value$validation_IoU), sd_IoU = stats::sd(value$validation_IoU),
    mean_best_epoch = mean(value$best_epoch),
    total_seconds = sum(value$seconds),
    peak_gpu_bytes = max(value$gpu_peak_bytes), stringsAsFactors = FALSE
  )
))
aggregate_summary <- aggregate_summary[
  order(-aggregate_summary$mean_IoU, -aggregate_summary$mean_F1), , drop = FALSE
]
utils::write.csv(
  aggregate_summary,
  file.path(output_dir, paste0("aggregate-summary-", screen_epochs, ".csv")),
  row.names = FALSE
)
selection <- list(
  winner = aggregate_summary[1L, , drop = FALSE],
  aggregate = aggregate_summary, folds = fold_summary,
  protocol = list(
    version = 1L, architecture = "PointNeXt-S", folds = fold_count,
    grouping = "source plot", samplers = samplers,
    feature_presets = feature_presets, hybrid = "70% reference + 30% rare core",
    rare_classes = c(2L, 3L, 5L), core_radius = 2,
    context_radius = 8, schedule_horizon = schedule_horizon,
    screen_epochs = screen_epochs, seed = seed,
    selection = "mean grouped-fold validation mIoU; F1 tie-break"
  )
)
saveRDS(selection, file.path(output_dir, paste0("selection-", screen_epochs, ".rds")))
print(aggregate_summary)
cat("Selected:", aggregate_summary$feature_preset[[1L]],
    aggregate_summary$sampler[[1L]], "\n")
