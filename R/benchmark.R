# Reproducible native runtime benchmarking. Run each checkpoint in a fresh R
# process so CUDA allocator peaks are attributable to one model.

#' Benchmark a native checkpoint on fixed crops
#'
#' @param checkpoint Native checkpoint path.
#' @param dataset A `pointnext_dataset` with an exactly matching feature schema.
#' @param native_dll Native point-operation backend.
#' @param device Torch device.
#' @param blocks Number of dataset blocks to process.
#' @param warmup Warm-up blocks excluded from timing.
#' @return One-row timing/memory result and classification metrics.
#' @export
cloudweaver_benchmark_checkpoint <- function(
    checkpoint,
    dataset,
    native_dll = NULL,
    device = "cuda",
    blocks = min(64L, length(dataset$blocks)),
    warmup = 3L
) {
  if (!inherits(dataset, "pointnext_dataset")) stop("dataset must be a pointnext_dataset.")
  blocks <- .cloudweaver_scalar_integer(blocks, "blocks")
  warmup <- .cloudweaver_scalar_integer(warmup, "warmup", 0L)
  blocks <- min(blocks, length(dataset$blocks))
  if (is.null(native_dll)) pointnext_native_load() else pointnext_native_load(native_dll)
  started <- proc.time()[["elapsed"]]
  model <- load_pointnext(checkpoint, device = device)
  load_seconds <- proc.time()[["elapsed"]] - started
  if (!identical(dataset$feature_schema, model$config$feature_schema)) {
    stop("Benchmark dataset and checkpoint feature schemas differ.")
  }
  memory <- function() {
    if (requireNamespace("ps", quietly = TRUE)) {
      as.numeric(ps::ps_memory_info(ps::ps_handle())[["rss"]])
    } else NA_real_
  }
  host_peak <- memory()
  run_block <- function(index) {
    value <- .block(dataset, index, model, training = FALSE, augment = FALSE)
    prediction <- with_no_grad(model(value$x, value$f)$argmax(dim = 2))
    if (grepl("^cuda", device)) torch::cuda_synchronize()
    list(prediction = as.integer(prediction$cpu()), truth = value$labels)
  }
  for (index in seq_len(min(warmup, blocks))) run_block(index)
  started <- proc.time()[["elapsed"]]
  truth <- prediction <- integer()
  for (index in seq_len(blocks)) {
    value <- run_block(index)
    truth <- c(truth, value$truth)
    prediction <- c(prediction, value$prediction)
    current <- memory()
    if (is.finite(current)) host_peak <- if (is.finite(host_peak)) max(host_peak, current) else current
  }
  seconds <- proc.time()[["elapsed"]] - started
  gpu_peak <- if (grepl("^cuda", device)) {
    torch::cuda_memory_stats()$allocated_bytes$all$peak
  } else NA_real_
  valid <- truth > 0L
  classes <- model$config$classes
  metrics <- .metrics_cm(
    matrix(
      tabulate((truth[valid] - 1L) * length(classes) + prediction[valid],
               nbins = length(classes)^2),
      nrow = length(classes), byrow = TRUE
    ),
    classes
  )
  summary <- data.frame(
    checkpoint = normalizePath(checkpoint, winslash = "/"),
    family = if (is.null(model$config$family)) model$config$preset else model$config$family,
    channels = model$config$in_channels,
    blocks = blocks,
    points = blocks * dataset$point_budget,
    load_seconds = load_seconds,
    inference_seconds = seconds,
    points_per_second = blocks * dataset$point_budget / seconds,
    host_peak_mb = host_peak / 1024^2,
    gpu_peak_mb = gpu_peak / 1024^2,
    checkpoint_mb = file.info(checkpoint)$size / 1024^2,
    accuracy = metrics$accuracy,
    macro_iou = metrics$macro[["IoU"]],
    macro_f1 = metrics$macro[["F1"]],
    stringsAsFactors = FALSE
  )
  list(summary = summary, metrics = metrics)
}
