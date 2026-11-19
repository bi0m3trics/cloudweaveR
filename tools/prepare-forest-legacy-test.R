# Convert exact ScanSect crop exports into a native pointnext_dataset without
# changing point order, features, labels, or crop membership.
args <- commandArgs(trailingOnly = TRUE)
if (!length(args) %in% 2:3) {
  stop("usage: prepare-forest-legacy-test.R EXPORTED_NPZ_DIR OUTPUT_DIR [CHECKPOINT]")
}
suppressPackageStartupMessages(library(cloudweaverR))
source_dir <- normalizePath(args[[1L]], winslash = "/", mustWork = TRUE)
output_dir <- normalizePath(args[[2L]], winslash = "/", mustWork = FALSE)
files <- sort(list.files(source_dir, "^crop-[0-9]+[.]npz$", full.names = TRUE))
if (!length(files)) stop("no exported ScanSect crops found")
source_contract <- jsonlite::fromJSON(file.path(source_dir, "contract.json"),
                                      simplifyVector = FALSE)
checkpoint <- if (length(args) == 3L) {
  normalizePath(args[[3L]], winslash = "/", mustWork = TRUE)
} else NULL
schema <- if (is.null(checkpoint)) {
  cloudweaver_model_spec("forest_tls_mls", epochs = 100L, seed = 43L)$feature_schema
} else {
  suppressPackageStartupMessages(library(torch))
  torch_load(checkpoint, device = "cpu")$config$feature_schema
}
if (!identical(schema$names,
               c("X", "Y", "Z", "hag", "Verticality", "Linearity", "Anisotropy"))) {
  stop("checkpoint does not use the expected forest eigen7 channels")
}
contract <- list(
  version = 1L,
  source = source_dir,
  source_contract = source_contract,
  files = basename(files),
  checkpoint = checkpoint,
  checkpoint_sha256 = if (is.null(checkpoint)) NULL else
    digest::digest(file = checkpoint, algo = "sha256"),
  schema = schema
)
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
contract_path <- file.path(output_dir, "contract.rds")
if (file.exists(contract_path) && !identical(readRDS(contract_path), contract)) {
  stop("output contains a different import contract")
}
if (!file.exists(contract_path)) saveRDS(contract, contract_path)
paths <- file.path(output_dir, sub("[.]npz$", ".rds", basename(files)))
for (index in seq_along(files)) {
  if (file.exists(paths[[index]])) next
  folder <- tempfile("cloudweaver-legacy-crop-")
  dir.create(folder)
  on.exit(unlink(folder, recursive = TRUE, force = TRUE), add = TRUE)
  members <- c("xyz.npy", "features.npy", "labels.npy")
  utils::unzip(files[[index]], files = members, exdir = folder)
  xyz <- cloudweaverR:::.cloudweaver_read_npy(file.path(folder, "xyz.npy"))
  features <- cloudweaverR:::.cloudweaver_read_npy(file.path(folder, "features.npy"))
  labels <- as.integer(cloudweaverR:::.cloudweaver_read_npy(
    file.path(folder, "labels.npy")
  ))
  if (ncol(xyz) != 3L || ncol(features) != 7L || nrow(xyz) != nrow(features) ||
      length(labels) != nrow(xyz) || any(!labels %in% 0:6) ||
      any(!is.finite(xyz)) || any(!is.finite(features))) {
    stop("invalid exported crop: ", files[[index]])
  }
  block <- list(xyz = xyz, features = features, labels = labels,
                source = files[[index]])
  temporary <- paste0(paths[[index]], ".tmp")
  saveRDS(block, temporary, compress = FALSE)
  if (!file.rename(temporary, paths[[index]])) stop("crop commit failed")
  unlink(folder, recursive = TRUE, force = TRUE)
}
sites <- sprintf("legacy-heldout-crop-%04d", seq_along(paths))
dataset <- pointnext_dataset(paths, sites, nrow(readRDS(paths[[1L]])$xyz), schema)
result <- list(dataset = dataset, contract = contract)
temporary <- file.path(output_dir, "dataset.rds.tmp")
saveRDS(result, temporary)
if (file.exists(file.path(output_dir, "dataset.rds"))) {
  unlink(file.path(output_dir, "dataset.rds"))
}
if (!file.rename(temporary, file.path(output_dir, "dataset.rds"))) {
  stop("dataset commit failed")
}
cat("prepared", length(paths), "paired legacy test crops\n")
