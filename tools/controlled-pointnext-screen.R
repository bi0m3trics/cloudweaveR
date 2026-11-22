# Controlled PointNeXt-S screen/continuation for the frozen Forest and DALES
# qualification datasets. Test data are intentionally never opened here.

args <- commandArgs(trailingOnly = TRUE)
if (!length(args) %in% 3:5 || !args[[1L]] %in% c("forest", "dales")) {
  stop(
    paste(
      "usage: controlled-pointnext-screen.R forest|dales PREPARED_RDS",
      "OUTPUT_DIR [ARM] [TARGET_EPOCH]"
    ),
    call. = FALSE
  )
}

family <- args[[1L]]
prepared_path <- normalizePath(args[[2L]], winslash = "/", mustWork = TRUE)
output_dir <- normalizePath(args[[3L]], winslash = "/", mustWork = FALSE)
requested_arm <- if (length(args) >= 4L) args[[4L]] else NULL
screen_epochs <- if (length(args) >= 5L) suppressWarnings(as.integer(args[[5L]])) else 25L
if (length(screen_epochs) != 1L || is.na(screen_epochs) ||
    screen_epochs < 1L || screen_epochs > 100L) {
  stop("TARGET_EPOCH must be one integer from 1 through 100.", call. = FALSE)
}
continuation <- !is.null(requested_arm) || screen_epochs != 25L
artifact_suffix <- if (screen_epochs == 25L) "" else paste0("-", screen_epochs)
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

suppressPackageStartupMessages(library(cloudweaverR))
suppressPackageStartupMessages(library(torch))
cloudweaverR:::pointnext_native_load()
torch_set_num_threads(4L)

seed <- if (family == "forest") 43L else 2026L
schedule_horizon <- 100L
beta <- 0.999
density_keep <- c(0.50, 1.00)
votes <- list(
  `1` = 0,
  `3` = 2 * pi * (0:2) / 3,
  `5` = 2 * pi * (0:4) / 5
)

prepared <- readRDS(prepared_path)
datasets <- prepared$datasets
training <- datasets$train
validation <- datasets$validation
if (length(intersect(unique(training$sites), unique(validation$sites)))) {
  stop("Spatial leakage: training and validation share a site.", call. = FALSE)
}
if (!is.null(datasets$test)) {
  # Only path/site metadata are inspected. Test blocks are never read.
  if (length(intersect(unique(training$sites), unique(datasets$test$sites))) ||
      length(intersect(unique(validation$sites), unique(datasets$test$sites)))) {
    stop("Spatial leakage: held-out test shares a site.", call. = FALSE)
  }
}

spec <- cloudweaver_model_spec(
  if (family == "forest") "forest_tls_mls" else "wui_als",
  epochs = schedule_horizon,
  seed = seed,
  feature_preset = if (family == "forest") "eigen7" else "eigen13"
)
spec$feature_schema <- training$feature_schema
classes <- unname(spec$classes)
if (!identical(training$feature_schema, validation$feature_schema)) {
  stop("Training and validation feature schemas differ.", call. = FALSE)
}

read_block <- function(value) {
  if (is.character(value)) readRDS(value) else value
}

block_class_counts <- function(blocks) {
  counts <- matrix(0L, nrow = length(blocks), ncol = length(classes))
  sites <- character(length(blocks))
  for (index in seq_along(blocks)) {
    block <- read_block(blocks[[index]])
    mask <- if (is.null(block$supervise)) {
      rep(TRUE, length(block$labels))
    } else {
      as.logical(block$supervise)
    }
    matched <- match(block$labels[mask], classes)
    counts[index, ] <- tabulate(matched[!is.na(matched)], nbins = length(classes))
    sites[[index]] <- if (is.null(block$site)) training$sites[[index]] else block$site
  }
  list(counts = counts, sites = sites)
}

source_banks <- if (length(training$banks)) training$banks else list(training$blocks)
bank_audits <- lapply(source_banks, block_class_counts)
all_counts <- do.call(rbind, lapply(bank_audits, `[[`, "counts"))
all_sites <- unlist(lapply(bank_audits, `[[`, "sites"), use.names = FALSE)
all_blocks <- unlist(source_banks, recursive = FALSE, use.names = FALSE)
if (is.character(source_banks[[1L]])) {
  all_blocks <- unlist(source_banks, use.names = FALSE)
}
supervised_per_block <- rowSums(all_counts)
eligibility_threshold <- pmax(16L, ceiling(0.0025 * supervised_per_block))
eligible <- vapply(seq_along(classes), function(class_index) {
  all_counts[, class_index] >= eligibility_threshold
}, logical(nrow(all_counts)))
if (is.null(dim(eligible))) eligible <- matrix(eligible, ncol = length(classes))
for (class_index in seq_along(classes)) {
  if (!any(eligible[, class_index])) eligible[, class_index] <- all_counts[, class_index] > 0
  if (!any(eligible[, class_index])) {
    stop("Training data contain no supervised points for class ", classes[[class_index]])
  }
}
presence <- colSums(eligible)
effective_number <- (1 - beta^presence) / (1 - beta)
effective_weights <- 1 / effective_number
effective_weights <- pmin(effective_weights / mean(effective_weights), 5)
effective_weights <- effective_weights / mean(effective_weights)

make_balanced_bank <- function(bank_seed, size = length(training$blocks)) {
  set.seed(bank_seed)
  target_class <- sample(seq_along(classes), size, replace = TRUE)
  selected <- vapply(target_class, function(class_index) {
    sample(which(eligible[, class_index]), 1L)
  }, integer(1L))
  list(
    blocks = all_blocks[selected],
    sites = all_sites[selected],
    target_class = target_class,
    source_index = selected
  )
}

balanced_bank_count <- max(3L, length(source_banks))
balanced <- lapply(seq_len(balanced_bank_count), function(bank) {
  make_balanced_bank(seed + 10000L + bank)
})
rare_training <- training
rare_training$blocks <- balanced[[1L]]$blocks
rare_training$sites <- balanced[[1L]]$sites
rare_training$banks <- lapply(balanced, `[[`, "blocks")
rare_training$signature <- digest::digest(
  list(
    method = "uniform-class-then-eligible-block-v1",
    beta = beta,
    threshold = "max(16,0.0025*supervised_points)",
    source = training$signature,
    selections = lapply(balanced, `[[`, "source_index")
  ),
  algo = "sha256"
)

original_weights <- prepared$class_weights
if (is.null(original_weights) || length(original_weights) != length(classes)) {
  stop("Prepared class weights are missing or invalid.", call. = FALSE)
}

arms <- data.frame(
  id = c("control", "rare", "density", "rare_density"),
  rare = c(FALSE, TRUE, FALSE, TRUE),
  density = c(FALSE, FALSE, TRUE, TRUE),
  stringsAsFactors = FALSE
)
if (!is.null(requested_arm)) {
  if (!requested_arm %in% arms$id) {
    stop("Unknown ARM: ", requested_arm, call. = FALSE)
  }
  arms <- arms[arms$id == requested_arm, , drop = FALSE]
}

protocol <- list(
  version = 1L,
  family = family,
  prepared_path = prepared_path,
  prepared_sha256 = digest::digest(file = prepared_path, algo = "sha256"),
  arms = arms,
  screen_epochs = screen_epochs,
  schedule_horizon = schedule_horizon,
  seed = seed,
  beta = beta,
  balanced_banks = balanced_bank_count,
  eligibility = "class points >= max(16, 0.25% of supervised block points)",
  density_augmentation = list(kind = "random_retention", keep = density_keep),
  selection = "highest validation macro IoU; macro F1 tie-break; test unopened",
  voting = "probability mean over fixed yaw views",
  vote_angles = votes
)
protocol_path <- file.path(
  output_dir,
  if (continuation) {
    paste0("protocol-", if (is.null(requested_arm)) "all" else requested_arm,
           "-", screen_epochs, ".rds")
  } else {
    "protocol.rds"
  }
)
if (file.exists(protocol_path)) {
  existing_protocol <- readRDS(protocol_path)
  legacy_protocol <- protocol
  legacy_protocol$balanced_banks <- NULL
  if (identical(existing_protocol, legacy_protocol)) {
    saveRDS(protocol, protocol_path)
  } else if (!identical(existing_protocol, protocol)) {
    stop("Output directory contains a different screen protocol.", call. = FALSE)
  }
} else {
  saveRDS(protocol, protocol_path)
}

class_audit <- data.frame(
  class = classes,
  original_weight = original_weights,
  eligible_blocks = presence,
  effective_number = effective_number,
  effective_weight = effective_weights,
  total_supervised_points = colSums(all_counts)
)
utils::write.csv(class_audit, file.path(output_dir, "class-audit.csv"), row.names = FALSE)
bank_audit <- do.call(rbind, lapply(seq_along(balanced), function(bank) {
  data.frame(
    bank = bank,
    unique_blocks = length(unique(balanced[[bank]]$source_index)),
    unique_block_fraction = length(unique(balanced[[bank]]$source_index)) /
      length(balanced[[bank]]$source_index),
    unique_sites = length(unique(balanced[[bank]]$sites)),
    target_class = classes,
    target_draws = tabulate(balanced[[bank]]$target_class, nbins = length(classes))
  )
}))
utils::write.csv(bank_audit, file.path(output_dir, "balanced-bank-audit.csv"), row.names = FALSE)

split_audit <- data.frame(
  partition = c("train", "validation", if (!is.null(datasets$test)) "test"),
  sites = c(
    length(unique(training$sites)),
    length(unique(validation$sites)),
    if (!is.null(datasets$test)) length(unique(datasets$test$sites))
  ),
  blocks = c(
    length(training$blocks),
    length(validation$blocks),
    if (!is.null(datasets$test)) length(datasets$test$blocks)
  )
)
utils::write.csv(split_audit, file.path(output_dir, "split-audit.csv"), row.names = FALSE)

# Fixed training subset used only after checkpoint selection to estimate the
# generalization gap. It never contributes to checkpoint selection.
set.seed(seed + 50000L)
audit_indices <- sort(sample(seq_along(training$blocks), min(64L, length(training$blocks))))
training_audit <- pointnext_dataset(
  training$blocks[audit_indices], training$sites[audit_indices],
  training$point_budget, training$feature_schema
)

initial_path <- file.path(output_dir, "initial.pt")
if (!file.exists(initial_path)) {
  set.seed(seed)
  torch_manual_seed(seed)
  initial_model <- cloudweaverR:::cloudweaver_build_model(spec, device = "cuda")
  cloudweaverR:::save_pointnext(initial_model, initial_path)
  rm(initial_model)
  gc()
}
initial_sha256 <- digest::digest(file = initial_path, algo = "sha256")

metrics_from_cm <- function(cm) {
  divide <- function(a, b) ifelse(b > 0, a / b, NA_real_)
  tp <- diag(cm)
  precision <- divide(tp, colSums(cm))
  recall <- divide(tp, rowSums(cm))
  iou <- divide(tp, rowSums(cm) + colSums(cm) - tp)
  f1 <- divide(2 * tp, rowSums(cm) + colSums(cm))
  dimnames(cm) <- list(truth = as.character(classes), prediction = as.character(classes))
  per_class <- data.frame(
    class = classes, precision = precision, recall = recall,
    F1 = f1, IoU = iou, support = rowSums(cm)
  )
  list(
    per_class = per_class,
    macro = colMeans(per_class[, 2:5, drop = FALSE], na.rm = TRUE),
    accuracy = divide(sum(tp), sum(cm)),
    confusion = cm
  )
}

rotate_view <- function(xyz, features, angle, schema) {
  cosine <- cos(angle)
  sine <- sin(angle)
  rotation <- matrix(c(cosine, -sine, sine, cosine), 2L, 2L, byrow = TRUE)
  xyz[, 1:2] <- xyz[, 1:2, drop = FALSE] %*% t(rotation)
  coordinate_channels <- schema$coordinate_channels
  if (length(coordinate_channels)) features[, coordinate_channels] <- xyz
  normal_x <- match("Nx", schema$names)
  normal_y <- match("Ny", schema$names)
  if (!is.na(normal_x) && !is.na(normal_y)) {
    features[, c(normal_x, normal_y)] <-
      features[, c(normal_x, normal_y), drop = FALSE] %*% t(rotation)
  }
  list(xyz = xyz, features = features)
}

evaluate_votes <- function(model, dataset, angles) {
  model$eval()
  class_count <- length(classes)
  confusion <- matrix(0, class_count, class_count)
  device <- model$parameters[[1L]]$device
  for (block_index in seq_along(dataset$blocks)) {
    block <- read_block(dataset$blocks[[block_index]])
    for (start in seq(1L, nrow(block$xyz), by = dataset$point_budget)) {
      source_index <- start:min(nrow(block$xyz), start + dataset$point_budget - 1L)
      scored_count <- length(source_index)
      padded_index <- if (scored_count < 256L) {
        c(source_index, rep(source_index[[1L]], 256L - scored_count))
      } else {
        source_index
      }
      xyz <- block$xyz[padded_index, , drop = FALSE]
      xyz <- sweep(xyz, 2L, colMeans(xyz))
      features <- block$features[padded_index, , drop = FALSE]
      probability_sum <- NULL
      for (angle in angles) {
        view <- rotate_view(xyz, features, angle, model$config$feature_schema)
        normalized <- sweep(
          sweep(view$features, 2L, model$config$feature_schema$center),
          2L, model$config$feature_schema$scale, "/"
        )
        x <- torch_tensor(
          array(view$xyz, c(1L, nrow(view$xyz), 3L)),
          dtype = torch_float(), device = device
        )
        f <- torch_tensor(
          array(t(normalized), c(1L, ncol(normalized), nrow(normalized))),
          dtype = torch_float(), device = device
        )
        probability <- with_no_grad(nnf_softmax(model(x, f), dim = 2))
        probability_sum <- if (is.null(probability_sum)) probability else probability_sum + probability
      }
      prediction <- as.integer(probability_sum$argmax(dim = 2)$cpu())[
        seq_len(scored_count)
      ]
      truth <- match(block$labels[source_index], classes)
      supervised <- if (is.null(block$supervise)) {
        rep(TRUE, scored_count)
      } else {
        as.logical(block$supervise[source_index])
      }
      valid <- !is.na(truth) & supervised
      confusion <- confusion + matrix(
        tabulate(
          (truth[valid] - 1L) * class_count + prediction[valid],
          nbins = class_count * class_count
        ),
        class_count, class_count, byrow = TRUE
      )
    }
  }
  metrics_from_cm(confusion)
}

history_rows <- function(checkpoint_dir, arm_id) {
  files <- list.files(
    checkpoint_dir, "^history-from-[0-9]+[.]rds$", full.names = TRUE
  )
  values <- unlist(lapply(files, readRDS), recursive = FALSE)
  if (!length(values)) return(data.frame())
  rows <- do.call(rbind, lapply(values, function(value) data.frame(
    arm = arm_id,
    epoch = value$epoch,
    loss = value$loss,
    validation_iou = unname(value$metrics$macro[["IoU"]]),
    validation_f1 = unname(value$metrics$macro[["F1"]]),
    validation_accuracy = value$metrics$accuracy,
    lr = value$lr,
    bank = value$bank,
    updates = value$updates,
    seconds = value$seconds,
    gpu_peak_bytes = value$gpu_peak_bytes,
    order_hash = value$order_hash,
    stringsAsFactors = FALSE
  )))
  rows[!duplicated(rows$epoch, fromLast = TRUE), ][order(rows$epoch), ]
}

summaries <- list()
all_history <- list()
for (arm_index in seq_len(nrow(arms))) {
  arm <- arms[arm_index, ]
  arm_dir <- file.path(output_dir, "arms", arm$id)
  checkpoint_dir <- file.path(arm_dir, "checkpoints")
  dir.create(checkpoint_dir, recursive = TRUE, showWarnings = FALSE)
  existing_summary <- file.path(
    arm_dir, paste0("arm-summary", artifact_suffix, ".csv")
  )
  if (file.exists(existing_summary) &&
      file.exists(file.path(
        arm_dir, paste0("vote-summary", artifact_suffix, ".csv")
      ))) {
    cached <- utils::read.csv(existing_summary, stringsAsFactors = FALSE)
    if (nrow(cached) == 1L && cached$epochs[[1L]] == screen_epochs &&
        identical(cached$initial_sha256[[1L]], initial_sha256)) {
      message("ARM ", arm$id, ": using completed metrics")
      summaries[[arm$id]] <- cached
      all_history[[arm$id]] <- history_rows(checkpoint_dir, arm$id)
      next
    }
  }
  arm_training <- if (arm$rare) rare_training else training
  weights <- if (arm$rare) effective_weights else original_weights
  model <- cloudweaverR:::load_pointnext(initial_path, device = "cuda")
  if (arm$density) {
    model$config$density_augmentation <- list(
      kind = "random_retention", keep = density_keep
    )
  }
  latest_path <- file.path(checkpoint_dir, "latest.pt")
  completed <- 0L
  if (file.exists(latest_path)) {
    latest_state <- torch_load(latest_path, device = "cpu")
    completed <- latest_state$epoch
    rm(latest_state)
    gc()
  }
  message("ARM ", arm$id, ": completed ", completed, "/", screen_epochs)
  if (completed < screen_epochs) {
    cloudweaverR:::train_pointnext(
      model,
      arm_training,
      validation,
      epochs = schedule_horizon,
      lr = spec$training$learning_rate,
      min_lr = spec$training$minimum_learning_rate,
      weight_decay = spec$training$weight_decay,
      class_weights = weights,
      label_smoothing = 0.2,
      seed = seed,
      augment = if (family == "forest") TRUE else FALSE,
      checkpoint_dir = checkpoint_dir,
      resume = if (completed) latest_path else NULL,
      max_epochs_this_run = screen_epochs - completed,
      batch_size = spec$training$batch_size,
      validation_batch_size = if (family == "forest") 8L else 8L,
      verbose = TRUE,
      loss = spec$training$loss,
      lovasz_weight = if (is.null(spec$training$lovasz_weight)) {
        1
      } else {
        spec$training$lovasz_weight
      },
      selection_metric = "IoU"
    )
  }
  rm(model)
  gc()

  history <- history_rows(checkpoint_dir, arm$id)
  if (!nrow(history) || max(history$epoch) != screen_epochs) {
    stop("Arm did not complete 25 epochs: ", arm$id, call. = FALSE)
  }
  all_history[[arm$id]] <- history
  best_path <- file.path(checkpoint_dir, "best.pt")
  best_state <- torch_load(best_path, device = "cpu")
  best_epoch <- best_state$epoch
  rm(best_state)
  best_model <- cloudweaverR:::load_pointnext(best_path, device = "cuda")
  train_metrics <- evaluate_pointnext(best_model, training_audit, batch_size = 1L)
  validation_metrics <- evaluate_pointnext(best_model, validation, batch_size = 8L)
  saveRDS(train_metrics, file.path(
    arm_dir, paste0("training-audit-metrics", artifact_suffix, ".rds")
  ))
  saveRDS(validation_metrics, file.path(
    arm_dir, paste0("validation-metrics", artifact_suffix, ".rds")
  ))
  utils::write.csv(
    validation_metrics$per_class,
    file.path(arm_dir, paste0("validation-per-class", artifact_suffix, ".csv")),
    row.names = FALSE
  )
  vote_rows <- list()
  for (vote_name in names(votes)) {
    message("ARM ", arm$id, ": ", vote_name, "-view validation")
    vote_metrics <- evaluate_votes(best_model, validation, votes[[vote_name]])
    saveRDS(
      vote_metrics,
      file.path(
        arm_dir,
        paste0("validation-votes-", vote_name, artifact_suffix, ".rds")
      )
    )
    vote_rows[[vote_name]] <- data.frame(
      arm = arm$id,
      votes = as.integer(vote_name),
      accuracy = vote_metrics$accuracy,
      macro_F1 = unname(vote_metrics$macro[["F1"]]),
      mIoU = unname(vote_metrics$macro[["IoU"]]),
      stringsAsFactors = FALSE
    )
  }
  vote_table <- do.call(rbind, vote_rows)
  utils::write.csv(
    vote_table,
    file.path(arm_dir, paste0("vote-summary", artifact_suffix, ".csv")),
    row.names = FALSE
  )
  summaries[[arm$id]] <- data.frame(
    arm = arm$id,
    rare = arm$rare,
    density = arm$density,
    initial_sha256 = initial_sha256,
    epochs = screen_epochs,
    best_epoch = best_epoch,
    updates = sum(history$updates),
    seconds = sum(history$seconds),
    best_validation_accuracy = validation_metrics$accuracy,
    best_validation_F1 = unname(validation_metrics$macro[["F1"]]),
    best_validation_IoU = unname(validation_metrics$macro[["IoU"]]),
    final_validation_IoU = history$validation_iou[history$epoch == screen_epochs],
    train_audit_F1 = unname(train_metrics$macro[["F1"]]),
    train_audit_IoU = unname(train_metrics$macro[["IoU"]]),
    train_validation_IoU_gap = unname(train_metrics$macro[["IoU"]]) -
      unname(validation_metrics$macro[["IoU"]]),
    best_checkpoint = normalizePath(best_path, winslash = "/"),
    stringsAsFactors = FALSE
  )
  utils::write.csv(
    summaries[[arm$id]],
    file.path(arm_dir, paste0("arm-summary", artifact_suffix, ".csv")),
    row.names = FALSE
  )
  rm(best_model)
  gc()
  utils::write.csv(
    do.call(rbind, summaries),
    file.path(output_dir, paste0("arm-summary", artifact_suffix, ".csv")),
    row.names = FALSE
  )
  utils::write.csv(
    do.call(rbind, all_history),
    file.path(output_dir, paste0("epoch-history", artifact_suffix, ".csv")),
    row.names = FALSE
  )
}

summary <- do.call(rbind, summaries)
winner <- summary[order(-summary$best_validation_IoU, -summary$best_validation_F1, summary$arm), ][1L, ]
selection <- list(
  winner = winner,
  summary = summary,
  protocol = protocol,
  note = "Validation-only selection. Held-out test data were not opened."
)
saveRDS(
  selection,
  file.path(output_dir, paste0("selection", artifact_suffix, ".rds"))
)
print(summary)
cat("Selected by validation mIoU:", winner$arm, "\n")
