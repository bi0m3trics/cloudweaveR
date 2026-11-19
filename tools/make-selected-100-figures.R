screen_root <- Sys.getenv(
  "CLOUDWEAVER_SCREEN_ROOT",
  "E:/lidar_temp/cloudweaverR-work/controlled-screen-25"
)
work_root <- Sys.getenv(
  "CLOUDWEAVER_WORK_ROOT",
  "E:/lidar_temp/cloudweaverR-work"
)
output <- Sys.getenv("CLOUDWEAVER_FIGURE_DIR", "docs/figures")
dir.create(output, recursive = TRUE, showWarnings = FALSE)

read_history <- function(path) {
  files <- list.files(path, "^history-from-[0-9]+[.]rds$", full.names = TRUE)
  values <- unlist(lapply(files, readRDS), recursive = FALSE)
  rows <- do.call(rbind, lapply(values, function(value) data.frame(
    epoch = value$epoch,
    IoU = unname(value$metrics$macro[["IoU"]]),
    F1 = unname(value$metrics$macro[["F1"]]),
    accuracy = value$metrics$accuracy
  )))
  rows[!duplicated(rows$epoch, fromLast = TRUE), ][order(rows$epoch), ]
}

cases <- list(
  forest = list(
    title = "Forest TLS/MLS",
    old = file.path(work_root, "forest-eigen7-100/run/checkpoints"),
    selected = file.path(screen_root, "forest/arms/rare/checkpoints"),
    old_label = "Original eigen7",
    selected_label = "Rare-balanced",
    classes = c("Ground", "Low veg", "Trunk", "Branches", "Foliage", "CWD", "Misc")
  ),
  dales = list(
    title = "DALES ALS",
    old = file.path(work_root, "dales-eigen13-100/run/checkpoints"),
    selected = file.path(screen_root, "dales/arms/density/checkpoints"),
    old_label = "Original eigen13",
    selected_label = "Density-augmented",
    classes = c("Ground", "Vegetation", "Cars", "Trucks", "Power lines", "Fences", "Poles", "Buildings")
  )
)

png(
  file.path(output, "selected-100-training-curves.png"),
  width = 1800, height = 900, res = 150
)
par(mfrow = c(1, 2), mar = c(4.6, 5.0, 3.5, 1.0), las = 1)
for (case in cases) {
  old <- read_history(case$old)
  selected <- read_history(case$selected)
  ylim <- range(c(old$IoU, selected$IoU))
  ylim <- ylim + c(-0.02, 0.02) * diff(ylim)
  plot(
    old$epoch, old$IoU, type = "l", lwd = 2, col = "#666666",
    xlab = "Epoch", ylab = "Validation macro IoU", ylim = ylim,
    main = case$title
  )
  lines(selected$epoch, selected$IoU, lwd = 2, col = "#0072B2")
  old_best <- old[which.max(old$IoU), ]
  selected_best <- selected[which.max(selected$IoU), ]
  points(old_best$epoch, old_best$IoU, pch = 16, col = "#666666", cex = 1.1)
  points(selected_best$epoch, selected_best$IoU, pch = 17, col = "#0072B2", cex = 1.2)
  label_positions <- if (abs(old_best$epoch - selected_best$epoch) < 5L) {
    c(1, 3)
  } else {
    c(2, 4)
  }
  text(
    c(old_best$epoch, selected_best$epoch),
    c(old_best$IoU, selected_best$IoU),
    sprintf("e%d: %.3f", c(old_best$epoch, selected_best$epoch),
            c(old_best$IoU, selected_best$IoU)),
    pos = label_positions, cex = 0.78
  )
  legend(
    "bottomright", legend = c(case$old_label, case$selected_label),
    col = c("#666666", "#0072B2"), lwd = 2, bty = "n"
  )
}
dev.off()

best_metrics <- function(path) {
  history <- read_history(path)
  epoch <- history$epoch[[which.max(history$IoU)]]
  files <- list.files(path, "^history-from-[0-9]+[.]rds$", full.names = TRUE)
  values <- unlist(lapply(files, readRDS), recursive = FALSE)
  matches <- which(vapply(values, function(value) value$epoch, integer(1L)) == epoch)
  values[[tail(matches, 1L)]]$metrics
}

png(
  file.path(output, "selected-100-class-comparison.png"),
  width = 1800, height = 900, res = 150
)
par(mfrow = c(1, 2), mar = c(6.2, 5.0, 3.8, 1.0), las = 1, cex.main = 0.86)
for (case in cases) {
  old <- best_metrics(case$old)
  selected <- best_metrics(case$selected)
  values <- rbind(old$per_class$F1, selected$per_class$F1)
  columns <- barplot(
    values, beside = TRUE, col = c("#999999", "#0072B2"),
    names.arg = case$classes, las = 2, ylim = c(0, 1.03),
    ylab = "Validation F1", main = paste(case$title, "best checkpoints")
  )
  legend(
    "bottomleft", legend = c(case$old_label, case$selected_label),
    fill = c("#999999", "#0072B2"), bty = "n"
  )
  delta <- selected$per_class$F1 - old$per_class$F1
  text(
    colMeans(columns), apply(values, 2, max), sprintf("%+.3f", delta),
    pos = 3, cex = 0.72
  )
}
dev.off()
