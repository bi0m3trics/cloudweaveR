# Grouped whole-plot preparation for controlled Forest PointNeXt-S screens.

.cloudweaver_sample_values <- function(values, size, replace = FALSE) {
  values[sample.int(length(values), size = size, replace = replace)]
}

.cloudweaver_forest_manifest_rows <- function(cache_dir) {
  if (!requireNamespace("jsonlite", quietly = TRUE)) stop("Install jsonlite.")
  manifests <- list.files(
    file.path(cache_dir, "spatial_cells"), "_cells[.]json$", full.names = TRUE
  )
  if (!length(manifests)) stop("No cloudweaveR cell manifests found.", call. = FALSE)
  rows <- do.call(rbind, lapply(manifests, function(path) {
    value <- jsonlite::fromJSON(path, simplifyVector = FALSE)
    do.call(rbind, lapply(value$cells, function(cell) data.frame(
      source = value$source, file = cell$file,
      original_split = cell$split, cell_x = cell$cell[[1L]],
      cell_y = cell$cell[[2L]], points = cell$points,
      stringsAsFactors = FALSE
    )))
  }))
  if (anyDuplicated(rows$file) || any(!file.exists(rows$file))) {
    stop("cloudweaveR manifests contain duplicate or missing cells.", call. = FALSE)
  }
  rows$plot <- tolower(tools::file_path_sans_ext(basename(rows$source)))
  rows$cell <- paste(rows$plot, rows$cell_x, rows$cell_y, sep = "::")
  rows
}

.cloudweaver_plot_folds <- function(rows, folds, seed) {
  totals <- stats::aggregate(points ~ plot, rows, sum)
  set.seed(seed)
  totals$tie <- runif(nrow(totals))
  totals <- totals[order(-totals$points, totals$tie), , drop = FALSE]
  load <- numeric(folds)
  assignment <- integer(nrow(totals))
  for (index in seq_len(nrow(totals))) {
    destination <- which.min(load)
    assignment[[index]] <- destination
    load[[destination]] <- load[[destination]] + totals$points[[index]]
  }
  stats::setNames(assignment, totals$plot)[rows$plot]
}

.cloudweaver_reference_crop <- function(cell, point_budget, radius, balanced) {
  n <- nrow(cell$xyz)
  center <- if (balanced) {
    pools <- split(seq_len(n), cell$labels)
    pool <- pools[[.cloudweaver_sample_values(names(pools), 1L)]]
    .cloudweaver_sample_values(pool, 1L)
  } else {
    sample.int(n, 1L)
  }
  delta <- sweep(cell$xyz[, 1:2, drop = FALSE], 2L, cell$xyz[center, 1:2])
  candidates <- which(rowSums(delta * delta) <= radius * radius)
  if (length(candidates) < 256L) candidates <- seq_len(n)
  selected <- .cloudweaver_sample_values(
    candidates, point_budget, replace = length(candidates) < point_budget
  )
  list(
    xyz = cell$xyz[selected, , drop = FALSE],
    features = cell$features[selected, , drop = FALSE],
    labels = cell$labels[selected], supervise = rep(TRUE, point_budget),
    anchor_class = cell$labels[[center]], sampling = "reference"
  )
}

.cloudweaver_rare_core_crop <- function(
    cell, point_budget, context_radius, core_radius, rare_classes
) {
  available <- intersect(rare_classes, unique(cell$labels))
  if (!length(available)) {
    block <- .cloudweaver_reference_crop(
      cell, point_budget, context_radius, balanced = TRUE
    )
    block$sampling <- "rare_fallback"
    return(block)
  }
  anchor_class <- .cloudweaver_sample_values(available, 1L)
  anchor <- .cloudweaver_sample_values(which(cell$labels == anchor_class), 1L)
  delta <- sweep(cell$xyz[, 1:2, drop = FALSE], 2L, cell$xyz[anchor, 1:2])
  distance2 <- rowSums(delta * delta)
  context <- which(distance2 <= context_radius * context_radius)
  core <- which(distance2 <= core_radius * core_radius)
  if (length(context) < 256L) context <- seq_len(nrow(cell$xyz))
  if (!length(core)) core <- anchor
  core_budget <- point_budget %/% 2L
  selected <- c(
    .cloudweaver_sample_values(
      core, core_budget, replace = length(core) < core_budget
    ),
    .cloudweaver_sample_values(
      context, point_budget - core_budget,
      replace = length(context) < point_budget - core_budget
    )
  )
  selected <- .cloudweaver_sample_values(selected, length(selected))
  list(
    xyz = cell$xyz[selected, , drop = FALSE],
    features = cell$features[selected, , drop = FALSE],
    labels = cell$labels[selected],
    supervise = distance2[selected] <= core_radius * core_radius,
    anchor_class = anchor_class, sampling = "rare_core"
  )
}

#' Prepare grouped whole-plot Forest cross-validation data
#'
#' Creates matched reference and rare-core crop banks. Each source plot belongs
#' to exactly one validation fold; the original cell-level train/test labels are
#' deliberately ignored because they do not isolate plots.
#'
#' @param cache_dir cloudweaveR cache containing `spatial_cells` manifests.
#' @param output_dir New or resumable preparation directory.
#' @param feature_preset `"eigen7"` or expanded `"eigen12"` geometry.
#' @param folds Number of grouped source-plot folds.
#' @param point_budget Points per training crop.
#' @param crops_per_cell Reference crops sampled per source cell and bank.
#' @param rare_crops_per_cell Rare-class core crops sampled per cell and bank.
#' @param context_radius Horizontal context radius in meters.
#' @param core_radius Supervised rare-anchor core radius in meters.
#' @param banks Number of reproducible crop banks.
#' @param threads Native geometry worker count.
#' @param seed Reproducible split and crop seed.
#' @param hybrid_rare_fraction Fraction of each hybrid epoch bank drawn from
#'   rare-class-centered, core-supervised crops.
#' @param rare_classes Forest class codes used for rare anchors.
#' @return Fold datasets and an auditable preparation contract.
cloudweaver_prepare_forest_cv <- function(
    cache_dir, output_dir, feature_preset = c("eigen7", "eigen12"),
    folds = 3L, point_budget = 16384L, crops_per_cell = 8L,
    rare_crops_per_cell = 4L, context_radius = 8, core_radius = 2,
    hybrid_rare_fraction = 0.30, rare_classes = c(2L, 3L, 5L),
    banks = 3L, threads = 8L, seed = 43L
) {
  feature_preset <- match.arg(feature_preset)
  folds <- .cloudweaver_scalar_integer(folds, "folds", 2L)
  point_budget <- .cloudweaver_scalar_integer(point_budget, "point_budget", 256L)
  crops_per_cell <- .cloudweaver_scalar_integer(crops_per_cell, "crops_per_cell")
  rare_crops_per_cell <- .cloudweaver_scalar_integer(
    rare_crops_per_cell, "rare_crops_per_cell"
  )
  banks <- .cloudweaver_scalar_integer(banks, "banks")
  threads <- .cloudweaver_scalar_integer(threads, "threads")
  if (!is.finite(context_radius) || !is.finite(core_radius) ||
      core_radius <= 0 || context_radius <= core_radius ||
      !is.finite(hybrid_rare_fraction) || hybrid_rare_fraction <= 0 ||
      hybrid_rare_fraction >= 1 || any(!rare_classes %in% 0:6)) {
    stop("Invalid crop geometry, hybrid fraction, or rare classes.", call. = FALSE)
  }
  rows <- .cloudweaver_forest_manifest_rows(cache_dir)
  if (length(unique(rows$plot)) < folds) stop("Fewer source plots than folds.")
  rows$fold <- as.integer(.cloudweaver_plot_folds(rows, folds, seed))
  schema <- cloudweaver_model_spec(
    "forest_tls_mls", epochs = 100L, seed = seed,
    feature_preset = feature_preset
  )$feature_schema
  contract <- list(
    version = 1L, algorithm = "grouped-plot-reference-hybrid-core-v1",
    source = normalizePath(cache_dir, winslash = "/"), rows = rows,
    schema = schema, folds = folds, point_budget = point_budget,
    crops_per_cell = crops_per_cell,
    rare_crops_per_cell = rare_crops_per_cell,
    context_radius = context_radius, core_radius = core_radius,
    hybrid_rare_fraction = hybrid_rare_fraction,
    rare_classes = as.integer(rare_classes), banks = banks,
    threads = threads, seed = as.integer(seed)
  )
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  contract_path <- file.path(output_dir, "contract.rds")
  if (file.exists(contract_path) && !identical(readRDS(contract_path), contract)) {
    stop("Forest CV output directory contains a different contract.", call. = FALSE)
  }
  if (!file.exists(contract_path)) .atomic_rds(contract, contract_path)

  records <- vector("list", nrow(rows))
  for (index in seq_len(nrow(rows))) {
    row <- rows[index, ]
    folder <- file.path(output_dir, "crops", sprintf("cell-%03d", index))
    dir.create(folder, recursive = TRUE, showWarnings = FALSE)
    reference <- file.path(folder, sprintf("reference-%02d.rds", seq_len(crops_per_cell)))
    validation <- file.path(folder, sprintf("validation-%02d.rds", seq_len(crops_per_cell)))
    rare <- file.path(folder, sprintf("rare-%02d.rds", seq_len(rare_crops_per_cell)))
    paths <- c(reference, validation, rare)
    if (!all(file.exists(paths))) {
      cell <- .cloudweaver_read_forest_cell(row$file, schema, threads)
      write_block <- function(block, path) {
        block$site <- row$plot
        block$cell <- row$cell
        block$source <- row$file
        temporary <- paste0(path, ".tmp")
        saveRDS(block, temporary, compress = FALSE)
        if (!file.rename(temporary, path)) stop("Crop commit failed: ", path)
      }
      for (crop in seq_along(reference)) {
        if (!file.exists(reference[[crop]])) {
          set.seed(seed + index * 1000L + crop)
          write_block(.cloudweaver_reference_crop(
            cell, point_budget, context_radius, TRUE
          ), reference[[crop]])
        }
        if (!file.exists(validation[[crop]])) {
          set.seed(seed + index * 1000L + 100L + crop)
          write_block(.cloudweaver_reference_crop(
            cell, point_budget, context_radius, FALSE
          ), validation[[crop]])
        }
      }
      for (crop in seq_along(rare)) if (!file.exists(rare[[crop]])) {
        set.seed(seed + index * 1000L + 200L + crop)
        write_block(.cloudweaver_rare_core_crop(
          cell, point_budget, context_radius, core_radius, rare_classes
        ), rare[[crop]])
      }
      rm(cell)
      gc()
    }
    records[[index]] <- data.frame(
      row = index, plot = row$plot, cell = row$cell, fold = row$fold,
      reference = I(list(reference)), validation = I(list(validation)),
      rare = I(list(rare)), stringsAsFactors = FALSE
    )
    message("forest CV features/crops ", index, "/", nrow(rows),
            ": ", feature_preset, " ", row$cell)
  }
  manifest <- do.call(rbind, records)
  fold_data <- lapply(seq_len(folds), function(fold) {
    train_rows <- which(rows$fold != fold)
    validation_rows <- which(rows$fold == fold)
    reference_paths <- unlist(manifest$reference[train_rows], use.names = FALSE)
    reference_sites <- rep(rows$plot[train_rows], each = crops_per_cell)
    validation_paths <- unlist(manifest$validation[validation_rows], use.names = FALSE)
    validation_sites <- rep(rows$plot[validation_rows], each = crops_per_cell)
    rare_paths <- unlist(manifest$rare[train_rows], use.names = FALSE)
    rare_sites <- rep(rows$plot[train_rows], each = rare_crops_per_cell)
    hybrid_banks <- lapply(seq_len(banks), function(bank) {
      set.seed(seed + fold * 10000L + bank)
      n <- length(reference_paths)
      use_rare <- sample.int(n, floor(n * hybrid_rare_fraction))
      value <- reference_paths
      value[use_rare] <- sample(rare_paths, length(use_rare), replace = TRUE)
      sample(value)
    })
    count <- numeric(7L)
    for (path in reference_paths) {
      block <- readRDS(path)
      count <- count + tabulate(block$labels + 1L, nbins = 7L)
    }
    frequency <- count / sum(count)
    weights <- pmin(1 / sqrt(pmax(frequency, 1e-6)), 5)
    weights <- weights / mean(weights)
    reference_dataset <- pointnext_dataset(
      reference_paths, reference_sites, point_budget, schema
    )
    hybrid_dataset <- reference_dataset
    hybrid_dataset$banks <- hybrid_banks
    hybrid_dataset$signature <- digest::digest(
      list(contract, fold, hybrid_banks), algo = "sha256"
    )
    list(
      fold = fold, reference = reference_dataset, hybrid = hybrid_dataset,
      validation = pointnext_dataset(
        validation_paths, validation_sites, point_budget, schema
      ), class_counts = count, class_weights = weights,
      training_plots = sort(unique(reference_sites)),
      validation_plots = sort(unique(validation_sites))
    )
  })
  result <- list(contract = contract, manifest = manifest, folds = fold_data)
  .atomic_rds(result, file.path(output_dir, "datasets.rds"))
  utils::write.csv(rows, file.path(output_dir, "fold-assignment.csv"), row.names = FALSE)
  result
}
