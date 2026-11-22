#!/usr/bin/env Rscript

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 3L || length(args) > 5L) {
  stop("Usage: production-long-run.R FAMILY PREPARED_RDS OUTPUT_DIR [TARGET_EPOCH] [HORIZON]")
}
family <- match.arg(args[[1L]], c("forest", "dales"))
prepared_path <- normalizePath(args[[2L]], winslash = "/", mustWork = TRUE)
output_dir <- normalizePath(args[[3L]], winslash = "/", mustWork = FALSE)
target_epoch <- if (length(args) >= 4L) as.integer(args[[4L]]) else 1000L
horizon <- if (length(args) >= 5L) as.integer(args[[5L]]) else 2000L
if (is.na(target_epoch) || is.na(horizon) || target_epoch < 1L ||
    horizon < target_epoch) stop("Require 1 <= TARGET_EPOCH <= HORIZON")
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

suppressPackageStartupMessages(library(cloudweaverR))
suppressPackageStartupMessages(library(torch))
cloudweaverR:::pointnext_native_load()
torch_set_num_threads(4L)

seed <- if (family == "forest") 43L else 2026L
prepared <- readRDS(prepared_path)
training <- prepared$datasets$train
validation <- prepared$datasets$validation
if (length(intersect(training$sites, validation$sites))) {
  stop("Training and validation share exact sites")
}
spec <- cloudweaver_model_spec(
  if (family == "forest") "forest_tls_mls" else "wui_als",
  epochs = horizon, seed = seed,
  feature_preset = if (family == "forest") "eigen7" else "eigen13"
)
spec$feature_schema <- training$feature_schema
if (!identical(training$feature_schema, validation$feature_schema)) {
  stop("Training and validation schemas differ")
}

protocol <- list(
  version = 1L, family = family, architecture = "PointNeXt-S",
  recipe = if (family == "forest") "eigen7-reference" else "eigen13-density",
  prepared_path = prepared_path,
  prepared_sha256 = digest::digest(file = prepared_path, algo = "sha256"),
  target_epoch = target_epoch, horizon = horizon, seed = seed,
  density_augmentation = if (family == "dales") c(.5, 1) else NULL,
  validation_warning = if (family == "forest") {
    "Cell-level validation shares plot identities; use grouped screen and external clouds for transfer claims."
  } else NULL,
  continuation = "Rerun with a larger TARGET_EPOCH not exceeding HORIZON"
)
protocol_path <- file.path(output_dir, "protocol.rds")
if (file.exists(protocol_path)) {
  old <- readRDS(protocol_path)
  comparable <- old
  comparable$target_epoch <- target_epoch
  if (!identical(comparable, protocol)) stop("Existing long-run protocol differs")
} else saveRDS(protocol, protocol_path)

initial_path <- file.path(output_dir, "initial.pt")
if (!file.exists(initial_path)) {
  set.seed(seed)
  torch_manual_seed(seed)
  model <- cloudweaverR:::cloudweaver_build_model(spec, device = "cuda")
  if (family == "dales") {
    model$config$density_augmentation <- list(
      kind = "random_retention", keep = c(.5, 1)
    )
  }
  cloudweaverR:::save_pointnext(model, initial_path)
  rm(model)
  gc()
}
checkpoint_dir <- file.path(output_dir, "checkpoints")
dir.create(checkpoint_dir, recursive = TRUE, showWarnings = FALSE)
latest_path <- file.path(checkpoint_dir, "latest.pt")
completed <- if (file.exists(latest_path)) {
  state <- torch_load(latest_path, device = "cpu")
  value <- as.integer(state$epoch)
  rm(state)
  value
} else 0L
message(family, " production: ", completed, "/", target_epoch,
        " (scheduler horizon ", horizon, ")")
if (completed < target_epoch) {
  model <- cloudweaverR:::load_pointnext(initial_path, device = "cuda")
  cloudweaverR:::train_pointnext(
    model, training, validation, epochs = horizon,
    lr = spec$training$learning_rate,
    min_lr = spec$training$minimum_learning_rate,
    weight_decay = spec$training$weight_decay,
    class_weights = prepared$class_weights, label_smoothing = .2,
    seed = seed, augment = family == "forest",
    checkpoint_dir = checkpoint_dir,
    resume = if (completed) latest_path else NULL,
    max_epochs_this_run = target_epoch - completed,
    batch_size = spec$training$batch_size,
    validation_batch_size = 8L, verbose = TRUE,
    loss = spec$training$loss,
    lovasz_weight = if (is.null(spec$training$lovasz_weight)) 1 else spec$training$lovasz_weight,
    selection_metric = "IoU"
  )
  rm(model)
  gc()
}

history_files <- list.files(
  checkpoint_dir, "^history-from-[0-9]+[.]rds$", full.names = TRUE
)
history <- unlist(lapply(history_files, readRDS), recursive = FALSE)
rows <- do.call(rbind, lapply(history, function(value) data.frame(
  epoch = value$epoch, loss = value$loss,
  validation_accuracy = value$metrics$accuracy,
  validation_F1 = unname(value$metrics$macro[["F1"]]),
  validation_IoU = unname(value$metrics$macro[["IoU"]]),
  learning_rate = value$lr, seconds = value$seconds,
  updates = value$updates, bank = value$bank,
  gpu_peak_bytes = value$gpu_peak_bytes, stringsAsFactors = FALSE
)))
rows <- rows[!duplicated(rows$epoch, fromLast = TRUE), ][order(rows$epoch), ]
utils::write.csv(rows, file.path(output_dir, "epoch-history.csv"), row.names = FALSE)
if (!nrow(rows) || max(rows$epoch) < target_epoch) stop("Long run is incomplete")

best_path <- file.path(checkpoint_dir, "best.pt")
best_state <- torch_load(best_path, device = "cpu")
summary <- data.frame(
  family = family, recipe = protocol$recipe, target_epoch = target_epoch,
  horizon = horizon, best_epoch = as.integer(best_state$epoch),
  best_validation_IoU = max(rows$validation_IoU),
  final_validation_IoU = rows$validation_IoU[rows$epoch == target_epoch],
  best_validation_F1 = rows$validation_F1[which.max(rows$validation_IoU)],
  best_validation_accuracy = rows$validation_accuracy[which.max(rows$validation_IoU)],
  minimum_loss = min(rows$loss), final_loss = rows$loss[rows$epoch == target_epoch],
  total_seconds = sum(rows$seconds),
  best_checkpoint = normalizePath(best_path, winslash = "/"),
  latest_checkpoint = normalizePath(latest_path, winslash = "/"),
  stringsAsFactors = FALSE
)
utils::write.csv(summary, file.path(output_dir, "summary.csv"), row.names = FALSE)
saveRDS(list(protocol = protocol, summary = summary, history = rows),
        file.path(output_dir, "result.rds"))
print(summary)
