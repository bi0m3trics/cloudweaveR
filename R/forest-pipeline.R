# Native import and crop preparation for frozen cloudweaveR spatial-cell caches.
# This keeps Python out of cloudweaveR while preserving the established
# seven-class feature and held-out-cell contracts.

.cloudweaver_read_npy <- function(path) {
  con <- file(path, "rb")
  on.exit(close(con), add = TRUE)
  magic <- readBin(con, "raw", 6L)
  if (!identical(as.integer(magic), c(147L, 78L, 85L, 77L, 80L, 89L))) {
    stop("Invalid NumPy array: ", path, call. = FALSE)
  }
  version <- readBin(con, "integer", 2L, size = 1L, signed = FALSE)
  header_length <- if (version[[1L]] == 1L) {
    readBin(con, "integer", 1L, size = 2L, signed = FALSE, endian = "little")
  } else {
    readBin(con, "integer", 1L, size = 4L, signed = FALSE, endian = "little")
  }
  header <- rawToChar(readBin(con, "raw", header_length))
  field <- function(pattern) {
    hit <- regmatches(header, regexec(pattern, header, perl = TRUE))[[1L]]
    if (length(hit) < 2L) stop("Unsupported NumPy header: ", header, call. = FALSE)
    hit[[2L]]
  }
  dtype <- field("['\"]descr['\"]\\s*:\\s*['\"]([^'\"]+)['\"]")
  if (grepl("fortran_order['\"]?\\s*:\\s*True", header)) {
    stop("Fortran-order NumPy arrays are unsupported.", call. = FALSE)
  }
  shape_text <- field("['\"]shape['\"]\\s*:\\s*\\(([^)]*)\\)")
  shape <- as.integer(regmatches(shape_text, gregexpr("[0-9]+", shape_text))[[1L]])
  if (!length(shape) || anyNA(shape) || any(shape < 0)) {
    stop("Invalid NumPy shape in ", path, call. = FALSE)
  }
  count <- prod(shape)
  read_uint32 <- function(connection, length) {
    value <- as.numeric(readBin(
      connection, "integer", length, size = 4L, signed = TRUE,
      endian = "little"
    ))
    value[value < 0] <- value[value < 0] + 2^32
    value
  }
  read_uint64 <- function() {
    bytes <- readBin(con, "raw", count * 8)
    if (length(bytes) != count * 8) return(numeric())
    starts <- seq.int(1, length(bytes), by = 8L)
    low_index <- as.vector(rbind(starts, starts + 1L, starts + 2L, starts + 3L))
    high_index <- low_index + 4L
    low_connection <- rawConnection(bytes[low_index], "rb")
    high_connection <- rawConnection(bytes[high_index], "rb")
    on.exit({close(low_connection); close(high_connection)}, add = TRUE)
    low <- read_uint32(low_connection, count)
    high <- read_uint32(high_connection, count)
    values <- low + high * 2^32
    if (any(values > 2^53)) {
      stop("uint64 NumPy values exceed exact R numeric range: ", path,
           call. = FALSE)
    }
    values
  }
  values <- switch(
    sub("^[<>=|]", "", dtype),
    f4 = readBin(con, "numeric", count, size = 4L, endian = "little"),
    f8 = readBin(con, "numeric", count, size = 8L, endian = "little"),
    i1 = readBin(con, "integer", count, size = 1L, signed = TRUE),
    u1 = readBin(con, "integer", count, size = 1L, signed = FALSE),
    i2 = readBin(con, "integer", count, size = 2L, signed = TRUE, endian = "little"),
    u2 = readBin(con, "integer", count, size = 2L, signed = FALSE, endian = "little"),
    i4 = readBin(con, "integer", count, size = 4L, signed = TRUE, endian = "little"),
    u4 = read_uint32(con, count),
    u8 = read_uint64(),
    stop("Unsupported NumPy dtype ", dtype, " in ", path, call. = FALSE)
  )
  if (length(values) != count) stop("Truncated NumPy array: ", path, call. = FALSE)
  if (length(shape) == 1L) return(values)
  if (length(shape) == 2L) return(matrix(values, nrow = shape[[1L]], byrow = TRUE))
  array(values, dim = rev(shape))
}

.cloudweaver_read_forest_cell <- function(
    path, schema = cloudweaver_forest_schema(), threads = 8L
) {
  folder <- tempfile("cloudweaver-npz-")
  dir.create(folder)
  on.exit(unlink(folder, recursive = TRUE, force = TRUE), add = TRUE)
  required <- c("xyz.npy", "hag.npy", "y.npy", "eigenfeatures.npy")
  extracted <- utils::unzip(path, files = required, exdir = folder)
  if (length(extracted) != length(required) ||
      !all(file.exists(file.path(folder, required)))) {
    stop("cloudweaveR cell is missing required arrays: ", path, call. = FALSE)
  }
  xyz <- .cloudweaver_read_npy(file.path(folder, "xyz.npy"))
  hag <- .cloudweaver_read_npy(file.path(folder, "hag.npy"))
  labels <- as.integer(.cloudweaver_read_npy(file.path(folder, "y.npy")))
  eigen <- .cloudweaver_read_npy(file.path(folder, "eigenfeatures.npy"))
  n <- nrow(xyz)
  if (ncol(xyz) != 3L || ncol(eigen) != 3L || length(hag) != n ||
      length(labels) != n || any(!labels %in% 0:6) ||
      any(!is.finite(xyz)) || any(!is.finite(hag)) || any(!is.finite(eigen))) {
    stop("Invalid cloudweaveR spatial-cell arrays: ", path, call. = FALSE)
  }
  if (identical(schema$feature_preset, "eigen12")) {
    geometry <- cloudweaver_forest_geometry(
      xyz, radius = schema$geometry$radius,
      min_neighbors = schema$geometry$min_neighbors,
      max_neighbors = schema$geometry$max_neighbors, threads = threads
    )
    features <- cbind(
      xyz, hag,
      geometry[, c(
        "Verticality", "Linearity", "Planarity", "Sphericity",
        "Anisotropy", "Nx", "Ny", "Nz"
      ), drop = FALSE]
    )
  } else {
    features <- cbind(xyz, hag, eigen)
  }
  colnames(features) <- schema$names
  list(xyz = xyz, features = features, labels = labels)
}

.cloudweaver_forest_crop <- function(cell, point_budget, radius, balanced) {
  n <- nrow(cell$xyz)
  center <- if (balanced) {
    pools <- split(seq_len(n), cell$labels)
    codes <- as.integer(names(pools))
    code <- codes[[sample.int(length(codes), 1L)]]
    pool <- pools[[as.character(code)]]
    pool[[sample.int(length(pool), 1L)]]
  } else {
    sample.int(n, 1L)
  }
  delta <- sweep(cell$xyz[, 1:2, drop = FALSE], 2L, cell$xyz[center, 1:2])
  candidates <- which(rowSums(delta * delta) <= radius * radius)
  if (length(candidates) < 256L) candidates <- seq_len(n)
  selected <- candidates[sample.int(
    length(candidates), point_budget,
    replace = length(candidates) < point_budget
  )]
  list(
    xyz = cell$xyz[selected, , drop = FALSE],
    features = cell$features[selected, , drop = FALSE],
    labels = cell$labels[selected]
  )
}

#' Import frozen cloudweaveR cells as native training datasets
#'
#' @param cache_dir cloudweaveR run directory containing `spatial_cells`.
#' @param output_dir New native crop-cache directory.
#' @param point_budget Fixed points per model crop.
#' @param train_crops_per_cell,validation_crops_per_cell,test_crops_per_cell
#'   Crop counts for each selected spatial cell.
#' @param validation_fraction Fraction of original training cells reserved for
#'   validation. Existing held-out test cells remain untouched.
#' @param crop_radius XY crop radius in meters.
#' @param seed Reproducible split and crop seed.
#' @param feature_preset Forest predictor contract: `"eigen7"` or
#'   `"eigen12"`.
#' @param threads Native geometry workers used by `"eigen12"`.
#' @return Prepared train, validation, and test datasets plus class weights.
#' @export
cloudweaver_prepare_forest <- function(
    cache_dir,
    output_dir,
    point_budget = 16384L,
    train_crops_per_cell = 8L,
    validation_crops_per_cell = 8L,
    test_crops_per_cell = 8L,
    validation_fraction = 0.20,
    crop_radius = 8,
    seed = 43L,
    feature_preset = c("eigen7", "eigen12"),
    threads = 8L
) {
  if (!requireNamespace("jsonlite", quietly = TRUE)) stop("Install jsonlite.")
  point_budget <- .cloudweaver_scalar_integer(point_budget, "point_budget", 256L)
  feature_preset <- match.arg(feature_preset)
  threads <- .cloudweaver_scalar_integer(threads, "threads")
  counts <- vapply(
    list(train_crops_per_cell, validation_crops_per_cell, test_crops_per_cell),
    .cloudweaver_scalar_integer, integer(1L), name = "crops_per_cell"
  )
  if (length(validation_fraction) != 1L || !is.finite(validation_fraction) ||
      validation_fraction <= 0 || validation_fraction >= 1 ||
      length(crop_radius) != 1L || !is.finite(crop_radius) || crop_radius <= 0) {
    stop("Invalid validation fraction or crop radius.", call. = FALSE)
  }
  manifests <- list.files(
    file.path(cache_dir, "spatial_cells"), "_cells[.]json$", full.names = TRUE
  )
  if (!length(manifests)) stop("No cloudweaveR cell manifests found.", call. = FALSE)
  rows <- do.call(rbind, lapply(manifests, function(path) {
    value <- jsonlite::fromJSON(path, simplifyVector = FALSE)
    do.call(rbind, lapply(value$cells, function(cell) data.frame(
      source = value$source,
      file = cell$file,
      original_split = cell$split,
      cell_x = cell$cell[[1L]],
      cell_y = cell$cell[[2L]],
      points = cell$points,
      stringsAsFactors = FALSE
    )))
  }))
  if (anyDuplicated(rows$file) || any(!file.exists(rows$file))) {
    stop("cloudweaveR manifests contain duplicate or missing cells.", call. = FALSE)
  }
  train_ids <- which(rows$original_split == "train")
  test_ids <- which(rows$original_split == "test")
  if (length(train_ids) < 2L || !length(test_ids)) stop("Train/test cells are required.")
  set.seed(seed)
  validation_ids <- sort(sample(
    train_ids,
    max(1L, min(length(train_ids) - 1L, round(length(train_ids) * validation_fraction)))
  ))
  rows$partition <- "train"
  rows$partition[validation_ids] <- "validation"
  rows$partition[test_ids] <- "test"
  rows$site <- paste0(
    tools::file_path_sans_ext(basename(rows$source)), "::",
    rows$cell_x, "::", rows$cell_y
  )
  schema <- cloudweaver_model_spec(
    "forest_tls_mls", epochs = 100L, seed = seed,
    feature_preset = feature_preset
  )$feature_schema
  contract <- list(
    version = 1L,
    source = normalizePath(cache_dir, winslash = "/"),
    source_manifest_hash = digest::digest(
      lapply(manifests, function(x) digest::digest(file = x, algo = "sha256")),
      algo = "sha256"
    ),
    point_budget = point_budget,
    crop_counts = counts,
    validation_fraction = validation_fraction,
    crop_radius = crop_radius,
    seed = as.integer(seed),
    feature_preset = feature_preset,
    threads = threads,
    rows = rows,
    schema = schema
  )
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  contract_path <- file.path(output_dir, "contract.rds")
  if (file.exists(contract_path) && !identical(readRDS(contract_path), contract)) {
    stop("Forest output directory contains a different contract.", call. = FALSE)
  }
  if (!file.exists(contract_path)) .atomic_rds(contract, contract_path)
  records <- list()
  class_counts <- numeric(7L)
  for (index in seq_len(nrow(rows))) {
    row <- rows[index, ]
    folder <- file.path(output_dir, row$partition, gsub("[^A-Za-z0-9_.-]", "_", row$site))
    dir.create(folder, recursive = TRUE, showWarnings = FALSE)
    number <- switch(
      row$partition,
      train = counts[[1L]], validation = counts[[2L]], test = counts[[3L]]
    )
    paths <- file.path(folder, sprintf("crop-%03d.rds", seq_len(number)))
    if (!all(file.exists(paths))) {
      set.seed(seed + index)
      cell <- .cloudweaver_read_forest_cell(row$file, schema, threads)
      for (crop_index in seq_len(number)) {
        block <- .cloudweaver_forest_crop(
          cell, point_budget, crop_radius, identical(row$partition, "train")
        )
        block$site <- row$site
        block$source <- row$file
        if (identical(row$partition, "train")) {
          class_counts <- class_counts + tabulate(block$labels + 1L, nbins = 7L)
        }
        temporary <- paste0(paths[[crop_index]], ".tmp")
        saveRDS(block, temporary, compress = FALSE)
        if (!file.rename(temporary, paths[[crop_index]])) stop("Crop commit failed.")
      }
      rm(cell)
      gc()
    } else if (identical(row$partition, "train")) {
      for (path in paths) {
        block <- readRDS(path)
        class_counts <- class_counts + tabulate(block$labels + 1L, nbins = 7L)
      }
    }
    records[[length(records) + 1L]] <- data.frame(
      partition = row$partition,
      site = row$site,
      path = paths,
      stringsAsFactors = FALSE
    )
    message("forest crops ", index, "/", nrow(rows), ": ", row$partition, " ", row$site)
  }
  manifest <- do.call(rbind, records)
  make_dataset <- function(partition) {
    selected <- manifest[manifest$partition == partition, , drop = FALSE]
    pointnext_dataset(selected$path, selected$site, point_budget, schema)
  }
  frequency <- class_counts / sum(class_counts)
  weights <- pmin(1 / sqrt(pmax(frequency, 1e-6)), 5)
  weights <- weights / mean(weights)
  result <- list(
    datasets = list(
      train = make_dataset("train"),
      validation = make_dataset("validation"),
      test = make_dataset("test")
    ),
    manifest = manifest,
    class_counts = class_counts,
    class_weights = weights,
    contract = contract
  )
  .atomic_rds(result, file.path(output_dir, "datasets.rds"))
  utils::write.csv(manifest, file.path(output_dir, "manifest.csv"), row.names = FALSE)
  result
}

.cloudweaver_with_seed <- function(seed, code) {
  had <- exists(".Random.seed", .GlobalEnv)
  saved <- if (had) get(".Random.seed", .GlobalEnv) else NULL
  on.exit({
    if (had) assign(".Random.seed", saved, .GlobalEnv)
    else if (exists(".Random.seed", .GlobalEnv)) rm(".Random.seed", envir = .GlobalEnv)
  })
  set.seed(as.integer(as.double(seed) %% 2147483647))
  force(code)
}

.cloudweaver_forest_labels <- function(path) {
  folder <- tempfile("cloudweaver-labels-")
  dir.create(folder)
  on.exit(unlink(folder, recursive = TRUE, force = TRUE), add = TRUE)
  utils::unzip(path, files = "y.npy", exdir = folder)
  labels <- as.integer(.cloudweaver_read_npy(file.path(folder, "y.npy")))
  if (!length(labels) || any(!labels %in% 0:6)) {
    stop("cloudweaveR cell contains invalid forest labels: ", path, call. = FALSE)
  }
  labels
}

.cloudweaver_dynamic_forest_dataset <- function(
    paths, length, point_budget, seed, branch_center_probability,
    minority_cell_multiplier, schema, partition
) {
  if (!length(paths)) stop("Dynamic forest partition contains no cells.")
  metadata <- lapply(paths, function(path) {
    labels <- .cloudweaver_forest_labels(path)
    pools <- lapply(5:6, function(value) which(labels == value))
    list(
      points = length(labels), labels = labels, minority = pools,
      minority_count = sum(lengths(pools))
    )
  })
  weights <- sqrt(vapply(metadata, `[[`, numeric(1L), "points"))
  minority_fraction <- vapply(
    metadata, function(x) x$minority_count / x$points, numeric(1L)
  )
  weights[minority_fraction >= 0.001] <-
    weights[minority_fraction >= 0.001] * minority_cell_multiplier
  minority_cells <- which(vapply(metadata, `[[`, integer(1L), "minority_count") > 0L)
  minority_weights <- weights[minority_cells]
  structure(list(
    blocks = as.list(seq_len(length)),
    sites = rep(paste0("dynamic-", partition), length),
    source_sites = normalizePath(paths, winslash = "/"),
    point_budget = as.integer(point_budget), feature_schema = schema,
    dynamic_forest = list(
      paths = normalizePath(paths, winslash = "/"), metadata = metadata,
      probability = weights / sum(weights), minority_cells = minority_cells,
      minority_probability = if (length(minority_weights)) {
        minority_weights / sum(minority_weights)
      } else numeric(),
      seed = as.integer(seed), branch_center_probability = branch_center_probability,
      partition = partition, epoch = 0L, cache = new.env(parent = emptyenv())
    ),
    signature = list(
      version = 1L, mode = .cloudweaver_dynamic_forest_signature_mode(),
      paths = vapply(paths, digest::digest, character(1L), file = TRUE, algo = "sha256"),
      length = as.integer(length), point_budget = as.integer(point_budget),
      seed = as.integer(seed), branch_center_probability = branch_center_probability,
      minority_cell_multiplier = minority_cell_multiplier, partition = partition
    )
  ), class = c("pointnext_dynamic_forest_dataset", "pointnext_dataset"))
}

.cloudweaver_dynamic_forest_block <- function(dataset, index) {
  spec <- dataset$dynamic_forest
  sample_seed <- as.double(spec$seed) +
    as.double(spec$epoch) * 1000003 + as.double(index - 1L)
  .cloudweaver_with_seed(sample_seed, {
    centered <- length(spec$minority_cells) &&
      runif(1) < spec$branch_center_probability
    cell_index <- if (centered) {
      spec$minority_cells[[sample.int(
        length(spec$minority_cells), 1L, prob = spec$minority_probability
      )]]
    } else {
      sample.int(length(spec$paths), 1L, prob = spec$probability)
    }
    meta <- spec$metadata[[cell_index]]
    center <- if (centered && meta$minority_count) {
      present <- which(lengths(meta$minority) > 0L)
      pool <- meta$minority[[present[[sample.int(length(present), 1L)]]]]
      pool[[sample.int(length(pool), 1L)]]
    } else sample.int(meta$points, 1L)
    key <- as.character(cell_index)
    if (!exists(key, spec$cache, inherits = FALSE)) {
      cell <- .cloudweaver_read_forest_cell(
        spec$paths[[cell_index]], dataset$feature_schema, threads = 1L
      )
      cell$knn <- .Call("pn_forest_knn_index", cell$xyz, PACKAGE = "cloudweaveR")
      assign(key, cell, spec$cache)
    }
    cell <- get(key, spec$cache, inherits = FALSE)
    selected <- .Call(
      "pn_forest_knn_query", cell$knn, as.integer(center),
      as.integer(dataset$point_budget), PACKAGE = "cloudweaveR"
    )
    if (length(selected) < dataset$point_budget) {
      selected <- c(selected, selected[sample.int(
        length(selected), dataset$point_budget - length(selected), replace = TRUE
      )])
    }
    selected <- selected[sample.int(length(selected), length(selected))]
    list(
      xyz = cell$xyz[selected, , drop = FALSE],
      features = cell$features[selected, , drop = FALSE],
      labels = cell$labels[selected]
    )
  })
}

#' Prepare cloudweaveR dynamic forest crops
#'
#' Reproduces the successful cloudweaveR training geometry: fresh deterministic
#' 3-D k-nearest-neighbor crops every epoch, point-centered minority sampling,
#' and spatially disjoint validation cells. No crop bank is frozen to disk.
#'
#' @param cache_dir cloudweaveR run directory containing `spatial_cells/train`.
#' @param validation_fraction Fraction of training cells withheld when the
#'   cloudweaveR cache has no `spatial_cells/test` partition. Existing test cells
#'   are preferred so the native run preserves the original spatial split.
#' @param point_budget Points per 3-D kNN crop.
#' @param train_crops_per_epoch Fresh training crops drawn each epoch.
#' @param validation_crops_per_cell Fixed validation crops per held-out cell.
#' @param branch_center_probability Probability of centering a training crop on
#'   cloudweaveR minority classes 5 or 6 (the historical argument name is retained).
#' @param minority_cell_multiplier Sampling multiplier for cells containing
#'   at least 0.1 percent minority points.
#' @param seed Reproducibility seed.
#' @return Prepared dynamic train and validation datasets plus class weights.
cloudweaver_prepare_forest_dynamic <- function(
    cache_dir, validation_fraction = 0.20, point_budget = 16384L,
    train_crops_per_epoch = 512L, validation_crops_per_cell = 8L,
    branch_center_probability = 0.60, minority_cell_multiplier = 2,
    seed = 43L
) {
  paths <- sort(list.files(
    file.path(cache_dir, "spatial_cells", "train"), "[.]npz$", full.names = TRUE
  ))
  if (length(paths) < 2L) stop("At least two cloudweaveR training cells are required.")
  if (!is.finite(validation_fraction) || validation_fraction <= 0 ||
      validation_fraction >= 1 || point_budget < 256L ||
      train_crops_per_epoch < 1L || validation_crops_per_cell < 1L ||
      !is.finite(branch_center_probability) || branch_center_probability < 0 ||
      branch_center_probability > 1 || !is.finite(minority_cell_multiplier) ||
      minority_cell_multiplier <= 0) stop("Invalid dynamic forest crop controls.")
  test_paths <- sort(list.files(
    file.path(cache_dir, "spatial_cells", "test"), "[.]npz$", full.names = TRUE
  ))
  if (length(test_paths)) {
    train_paths <- paths
    validation_paths <- test_paths
  } else {
    validation_ids <- .cloudweaver_with_seed(seed, sort(sample.int(
      length(paths), max(1L, min(length(paths) - 1L,
                                 round(length(paths) * validation_fraction)))
    )))
    train_paths <- paths[-validation_ids]
    validation_paths <- paths[validation_ids]
  }
  schema <- cloudweaver_model_spec(
    "forest_tls_mls", epochs = 100L, seed = seed, feature_preset = "eigen7"
  )$feature_schema
  train <- .cloudweaver_dynamic_forest_dataset(
    train_paths, train_crops_per_epoch, point_budget, seed,
    branch_center_probability, minority_cell_multiplier, schema, "train"
  )
  validation <- .cloudweaver_dynamic_forest_dataset(
    validation_paths, length(validation_paths) * validation_crops_per_cell,
    point_budget, seed + 100000L, 0.5, 1, schema, "validation"
  )
  counts <- Reduce(`+`, lapply(train$dynamic_forest$metadata, function(x) {
    tabulate(x$labels + 1L, nbins = 7L)
  }))
  total <- sum(counts); beta <- (total - 1) / total
  raw <- (1 - beta) / pmax(1 - beta^counts, 1e-12)
  weights <- pmin(raw / mean(raw), 5)
  list(
    version = 1L, mode = "cloudweaver_dynamic_knn_3d",
    datasets = list(train = train, validation = validation),
    class_counts = counts, class_weights = weights,
    train_cells = train_paths, validation_cells = validation_paths
  )
}
