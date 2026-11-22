# Run one fixed-crop checkpoint benchmark. Invoke this script once per model so
# model load, CUDA allocation, and process RSS begin in a fresh R process.
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 3L) {
  stop("usage: benchmark-fixed-crops.R CHECKPOINT DATASET OUTPUT_PREFIX")
}
suppressPackageStartupMessages(library(cloudweaverR))
checkpoint <- normalizePath(args[[1L]], winslash = "/", mustWork = TRUE)
dataset_path <- normalizePath(args[[2L]], winslash = "/", mustWork = TRUE)
prefix <- normalizePath(args[[3L]], winslash = "/", mustWork = FALSE)
cloudweaverR:::pointnext_native_load()
value <- readRDS(dataset_path)
if (!is.null(value$dataset)) value <- value$dataset
result <- cloudweaverR:::cloudweaver_benchmark_checkpoint(
  checkpoint, value, device = "cuda", blocks = length(value$blocks), warmup = 3L
)
dir.create(dirname(prefix), recursive = TRUE, showWarnings = FALSE)
saveRDS(result, paste0(prefix, ".rds"))
utils::write.csv(result$summary, paste0(prefix, "-summary.csv"), row.names = FALSE)
utils::write.csv(result$metrics$per_class, paste0(prefix, "-per-class.csv"),
                 row.names = FALSE)
print(result$summary)
