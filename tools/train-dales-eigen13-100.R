# Reproducible 100-epoch DALES eigen13 qualification run. The fixed test crops
# are opened only after training and best-checkpoint selection complete.
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 3L) {
  stop("usage: train-dales-eigen13-100.R PREPARED_DATA RUN_DIR TEST_DATA")
}
suppressPackageStartupMessages(library(cloudweaverR))
suppressPackageStartupMessages(library(torch))
prepared_path <- normalizePath(args[[1L]], winslash = "/", mustWork = TRUE)
run_dir <- normalizePath(args[[2L]], winslash = "/", mustWork = FALSE)
test_path <- normalizePath(args[[3L]], winslash = "/", mustWork = TRUE)
prepared <- readRDS(prepared_path)
spec <- cloudweaver_model_spec("wui_als", epochs = 100L, seed = 2026L,
                               feature_preset = "eigen13")
# The feature cache records exact upstream software and preprocessing metadata;
# it is part of the model contract, not reconstructed from current defaults.
spec$feature_schema <- prepared$config$schema
if (!identical(prepared$datasets$train$feature_schema, spec$feature_schema) ||
    !identical(prepared$datasets$validation$feature_schema, spec$feature_schema)) {
  stop("prepared DALES schemas do not match the run specification")
}
cloudweaverR:::pointnext_native_load()
dir.create(run_dir, recursive = TRUE, showWarnings = FALSE)
saveRDS(cloudweaverR:::cloudweaver_backend_info(), file.path(run_dir, "backend-info.rds"))
latest <- file.path(run_dir, "checkpoints", "latest.pt")
resume <- if (file.exists(latest)) latest else NULL
fit <- cloudweaver_train(
  spec, prepared, run_dir, device = "cuda", resume = resume,
  augment = FALSE, label_smoothing = 0.2, selection_metric = "IoU",
  max_epochs_this_run = 100L, validation_batch_size = 8L, verbose = TRUE
)
best_path <- file.path(run_dir, "checkpoints", "best.pt")
best <- cloudweaverR:::load_pointnext(best_path, device = "cuda")
test_value <- readRDS(test_path)
test <- if (is.null(test_value$dataset)) test_value else test_value$dataset
if (!identical(test$feature_schema, best$config$feature_schema)) {
  stop("held-out test schema does not match the selected checkpoint")
}
metrics <- evaluate_pointnext(best, test)
saveRDS(metrics, file.path(run_dir, "held-out-test-metrics.rds"))
utils::write.csv(metrics$per_class,
                 file.path(run_dir, "held-out-test-per-class.csv"),
                 row.names = FALSE)
summary <- data.frame(
  checkpoint = normalizePath(best_path, winslash = "/"),
  epochs_planned = 100L,
  selected_epoch = torch_load(best_path, device = "cpu")$epoch,
  accuracy = metrics$accuracy,
  macro_iou = metrics$macro[["IoU"]],
  macro_f1 = metrics$macro[["F1"]],
  test_tiles = length(unique(test$sites)),
  test_crops = length(test$blocks),
  scored_point_appearances = length(test$blocks) * test$point_budget,
  stringsAsFactors = FALSE
)
utils::write.csv(summary, file.path(run_dir, "held-out-test-summary.csv"),
                 row.names = FALSE)
print(summary)
