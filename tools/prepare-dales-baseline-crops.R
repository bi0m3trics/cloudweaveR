# Adapt the fixed eigen13 held-out crops to an older DALES checkpoint's exact
# channel order. This does not resample points, change labels, or infer an
# intensity range. The declared uint16 contract reverses IntensityNormalized
# to RawIntensity so the historical checkpoint applies its own /65535 scale.
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 3L) {
  stop("usage: prepare-dales-baseline-crops.R TEST_DATA CHECKPOINT OUTPUT_DIR")
}
suppressPackageStartupMessages(library(cloudweaverR))
suppressPackageStartupMessages(library(torch))
source_path <- normalizePath(args[[1L]], winslash = "/", mustWork = TRUE)
checkpoint <- normalizePath(args[[2L]], winslash = "/", mustWork = TRUE)
output_dir <- normalizePath(args[[3L]], winslash = "/", mustWork = FALSE)
source <- readRDS(source_path)
if (!is.null(source$dataset)) source <- source$dataset
if (!inherits(source, "pointnext_dataset")) stop("TEST_DATA has no pointnext_dataset")
state <- torch_load(checkpoint, device = "cpu")
target_schema <- state$config$feature_schema
source_schema <- source$feature_schema
contract <- list(
  version = 1L,
  source = source_path,
  source_schema = source_schema,
  checkpoint = checkpoint,
  checkpoint_sha256 = digest::digest(file = checkpoint, algo = "sha256"),
  target_schema = target_schema,
  intensity_translation = "IntensityNormalized * 65535 under declared uint16 contract"
)
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
contract_path <- file.path(output_dir, "contract.rds")
if (file.exists(contract_path) && !identical(readRDS(contract_path), contract)) {
  stop("output directory contains a different adaptation contract")
}
if (!file.exists(contract_path)) saveRDS(contract, contract_path)

paths <- file.path(output_dir, sprintf("crop-%04d.rds", seq_along(source$blocks)))
for (index in seq_along(source$blocks)) {
  if (file.exists(paths[[index]])) next
  block <- source$blocks[[index]]
  if (is.character(block)) block <- readRDS(block)
  values <- block$features
  colnames(values) <- source_schema$names
  missing <- setdiff(target_schema$names, colnames(values))
  if (length(missing) && !identical(missing, "RawIntensity")) {
    stop("cannot adapt missing channel(s): ", paste(missing, collapse = ", "))
  }
  if ("RawIntensity" %in% target_schema$names) {
    if (!"IntensityNormalized" %in% colnames(values)) {
      stop("source lacks IntensityNormalized")
    }
    values <- cbind(values, RawIntensity = values[, "IntensityNormalized"] * 65535)
  }
  block$features <- unname(values[, target_schema$names, drop = FALSE])
  temporary <- paste0(paths[[index]], ".tmp")
  saveRDS(block, temporary, compress = FALSE)
  if (!file.rename(temporary, paths[[index]])) stop("crop commit failed")
}
adapted <- pointnext_dataset(
  paths, source$sites, source$point_budget, target_schema
)
result <- list(dataset = adapted, contract = contract)
temporary <- file.path(output_dir, "dataset.rds.tmp")
saveRDS(result, temporary)
if (file.exists(file.path(output_dir, "dataset.rds"))) {
  unlink(file.path(output_dir, "dataset.rds"))
}
if (!file.rename(temporary, file.path(output_dir, "dataset.rds"))) {
  stop("dataset commit failed")
}
cat("prepared", length(paths), "fixed crops with", length(target_schema$names),
    "channels\n")
