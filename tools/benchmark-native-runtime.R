# Benchmark a cloudweaverR checkpoint in a fresh R process. This is the native
# counterpart to benchmark-openpoints-runtime.py and measures model-only CUDA
# inference on already resident tensors.
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 6L) {
  stop(
    "usage: benchmark-native-runtime.R CHECKPOINT OUTPUT BATCH POINTS WARMUP ITERATIONS"
  )
}
suppressPackageStartupMessages(library(cloudweaverR))
suppressPackageStartupMessages(library(torch))
checkpoint <- normalizePath(args[[1L]], winslash = "/", mustWork = TRUE)
output <- normalizePath(args[[2L]], winslash = "/", mustWork = FALSE)
batch_size <- as.integer(args[[3L]])
points_per_crop <- as.integer(args[[4L]])
warmup <- as.integer(args[[5L]])
iterations <- as.integer(args[[6L]])
if (anyNA(c(batch_size, points_per_crop, warmup, iterations)) ||
    min(batch_size, points_per_crop, iterations) < 1L || warmup < 0L) {
  stop("invalid benchmark dimensions")
}

cloudweaverR:::pointnext_native_load()
load_started <- proc.time()[["elapsed"]]
model <- cloudweaverR:::load_pointnext(checkpoint, device = "cuda")
torch::cuda_synchronize()
load_seconds <- proc.time()[["elapsed"]] - load_started
torch::torch_manual_seed(43)
x <- torch_randn(c(batch_size, points_per_crop, 3L), device = "cuda")
f <- torch_randn(
  c(batch_size, model$config$in_channels, points_per_crop), device = "cuda"
)
f[, 1:3, ] <- x$transpose(2, 3)
forward <- function() with_no_grad(model(x, f))
if (warmup) for (index in seq_len(warmup)) forward()
torch::cuda_synchronize()
memory <- function() {
  if (!requireNamespace("ps", quietly = TRUE)) return(NA_real_)
  as.numeric(ps::ps_memory_info(ps::ps_handle())[["rss"]])
}
host_peak <- memory()
started <- proc.time()[["elapsed"]]
for (index in seq_len(iterations)) {
  forward()
  current <- memory()
  if (is.finite(current)) {
    host_peak <- if (is.finite(host_peak)) max(host_peak, current) else current
  }
}
torch::cuda_synchronize()
seconds <- proc.time()[["elapsed"]] - started
gpu_peak <- torch::cuda_memory_stats()$allocated_bytes$all$peak
total_points <- batch_size * points_per_crop * iterations
result <- list(
  runtime = "R torch + LibTorch + cloudweaverR C++/CUDA",
  precision = "float32",
  checkpoint = checkpoint,
  batch_size = batch_size,
  points_per_crop = points_per_crop,
  iterations = iterations,
  load_seconds = load_seconds,
  inference_seconds = seconds,
  points = total_points,
  points_per_second = total_points / seconds,
  host_peak_mb = host_peak / 1024^2,
  gpu_peak_mb = gpu_peak / 1024^2,
  checkpoint_mb = file.info(checkpoint)$size / 1024^2,
  torch = as.character(utils::packageVersion("torch")),
  cuda = Sys.getenv("CUDA", unset = NA_character_),
  device = paste0("cuda:", cuda_current_device())
)
dir.create(dirname(output), recursive = TRUE, showWarnings = FALSE)
temporary <- paste0(output, ".tmp")
jsonlite::write_json(result, temporary, pretty = TRUE, auto_unbox = TRUE,
                     na = "null")
if (file.exists(output)) unlink(output)
if (!file.rename(temporary, output)) stop("benchmark result commit failed")
print(result)
