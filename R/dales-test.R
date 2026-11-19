# Official DALES test-tile crop preparation using the exact saved feature
# schema. Test labels are consumed only after checkpoint selection.

#' Prepare held-out DALES test crops
#'
#' @param feature_dir Feature directory with a manifest containing test tiles.
#' @param output_dir New or matching crop directory.
#' @param feature_schema DALES schema used by the model.
#' @param point_budget Fixed points per crop.
#' @param crops_per_tile Number of uniformly anchored test crops per tile.
#' @param crop_radius XY radius in meters.
#' @param seed Reproducible test sampling seed.
#' @return A native `pointnext_dataset` and its manifest.
#' @export
cloudweaver_prepare_dales_test <- function(
    feature_dir,
    output_dir,
    feature_schema = cloudweaver_wui_schema("eigen13"),
    point_budget = 4096L,
    crops_per_tile = 64L,
    crop_radius = 8,
    seed = 2027L
) {
  files <- readRDS(file.path(feature_dir, "manifest.rds"))
  files <- files[files$split == "test", , drop = FALSE]
  if (!nrow(files)) stop("Feature manifest contains no DALES test tiles.")
  point_budget <- .cloudweaver_scalar_integer(point_budget, "point_budget", 256L)
  crops_per_tile <- .cloudweaver_scalar_integer(crops_per_tile, "crops_per_tile")
  contract <- list(
    version = 1L,
    files = files,
    feature_schema = feature_schema,
    point_budget = point_budget,
    crops_per_tile = crops_per_tile,
    crop_radius = crop_radius,
    seed = as.integer(seed)
  )
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  contract_path <- file.path(output_dir, "contract.rds")
  if (file.exists(contract_path) && !identical(readRDS(contract_path), contract)) {
    stop("DALES test output contains a different contract.")
  }
  if (!file.exists(contract_path)) .atomic_rds(contract, contract_path)
  records <- list()
  for (index in seq_len(nrow(files))) {
    row <- files[index, ]
    folder <- file.path(output_dir, row$tile)
    dir.create(folder, recursive = TRUE, showWarnings = FALSE)
    paths <- file.path(folder, sprintf("crop-%04d.rds", seq_len(crops_per_tile)))
    if (!all(file.exists(paths))) {
      columns <- c("X", "Y", "Z", "SemClass", "InsClass", "PointID", feature_schema$names)
      d <- .dales_read_feature_data(row$path, columns, schema = feature_schema)
      eligible <- which(d$SemClass %in% 1:8)
      if (length(eligible) < 256L) stop("DALES test tile has too few labeled points: ", row$tile)
      set.seed(seed + index)
      centers <- eligible[sample.int(length(eligible), crops_per_tile, replace = length(eligible) < crops_per_tile)]
      xyz <- as.matrix(d[, c("X", "Y", "Z"), with = FALSE])
      neighborhoods <- .Call(
        "pn_dales_crop_indices", xyz, xyz[centers, 1:2, drop = FALSE],
        as.double(crop_radius), PACKAGE = "cloudweaverR"
      )
      for (crop_index in seq_along(neighborhoods)) {
        selected <- neighborhoods[[crop_index]]
        if (length(selected) < 256L) selected <- eligible
        selected <- sample(selected, point_budget, replace = length(selected) < point_budget)
        block <- list(
          xyz = xyz[selected, , drop = FALSE],
          features = as.matrix(d[selected, feature_schema$names, with = FALSE]),
          labels = as.integer(d$SemClass[selected]),
          point_id = d$PointID[selected],
          site = row$tile,
          source = row$path
        )
        temporary <- paste0(paths[[crop_index]], ".tmp")
        saveRDS(block, temporary, compress = FALSE)
        if (!file.rename(temporary, paths[[crop_index]])) stop("DALES test crop commit failed.")
      }
      rm(d, xyz, neighborhoods)
      gc()
    }
    records[[index]] <- data.frame(site = row$tile, path = paths, stringsAsFactors = FALSE)
    message("DALES test crops ", index, "/", nrow(files), ": ", row$tile)
  }
  manifest <- do.call(rbind, records)
  dataset <- pointnext_dataset(
    manifest$path, manifest$site, point_budget, feature_schema
  )
  result <- list(dataset = dataset, manifest = manifest, contract = contract)
  .atomic_rds(result, file.path(output_dir, "dataset.rds"))
  utils::write.csv(manifest, file.path(output_dir, "manifest.csv"), row.names = FALSE)
  result
}
