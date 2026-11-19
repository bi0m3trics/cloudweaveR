root <- Sys.getenv(
  "CLOUDWEAVER_SCREEN_ROOT",
  "E:/lidar_temp/cloudweaverR-work/controlled-screen-25"
)
output <- Sys.getenv(
  "CLOUDWEAVER_FIGURE_DIR",
  "docs/figures"
)
dir.create(output, recursive = TRUE, showWarnings = FALSE)

families <- c(forest = "Forest TLS/MLS", dales = "DALES ALS")
arm_labels <- c(
  control = "Control", rare = "Rare balancing",
  density = "Density", rare_density = "Rare + density"
)
arm_colors <- c(
  control = "#4D4D4D", rare = "#0072B2",
  density = "#D55E00", rare_density = "#009E73"
)

png(
  file.path(output, "controlled-screen-curves.png"),
  width = 1800, height = 900, res = 150
)
par(mfrow = c(1, 2), mar = c(4.5, 4.7, 3.2, 1.0), las = 1)
for (family in names(families)) {
  history <- read.csv(file.path(root, family, "epoch-history.csv"))
  ylim <- range(history$validation_iou)
  plot(
    NA, xlim = c(1, 25), ylim = ylim,
    xlab = "Epoch", ylab = "Validation macro IoU",
    main = families[[family]], xaxt = "n"
  )
  axis(1, at = c(1, 5, 10, 15, 20, 25))
  grid(col = "#E5E5E5")
  for (arm in names(arm_labels)) {
    values <- history[history$arm == arm, ]
    lines(
      values$epoch, values$validation_iou,
      col = arm_colors[[arm]], lwd = 2
    )
    points(
      values$epoch, values$validation_iou,
      col = arm_colors[[arm]], pch = 16, cex = 0.45
    )
  }
  legend(
    "bottomright", legend = unname(arm_labels),
    col = arm_colors[names(arm_labels)], lwd = 2,
    bty = "n", cex = 0.86
  )
}
dev.off()

read_votes <- function(family) {
  folders <- list.dirs(file.path(root, family, "arms"), recursive = FALSE)
  do.call(rbind, lapply(folders, function(folder) {
    read.csv(file.path(folder, "vote-summary.csv"))
  }))
}

png(
  file.path(output, "controlled-screen-summary.png"),
  width = 1800, height = 1500, res = 150
)
layout(matrix(1:4, nrow = 2, byrow = TRUE))
par(mar = c(6.0, 5.7, 4.5, 1.2), mgp = c(3.4, 0.8, 0), las = 1)
for (family in names(families)) {
  votes <- read_votes(family)
  single <- votes[votes$votes == 1, ]
  three <- votes[votes$votes == 3, ]
  single <- single[match(names(arm_labels), single$arm), ]
  three <- three[match(names(arm_labels), three$arm), ]
  values <- rbind(single$mIoU, three$mIoU)
  x <- seq_along(arm_labels)
  plot(
    x, single$mIoU,
    pch = 16, cex = 1.2, col = "#666666",
    xaxt = "n", xlab = "", ylab = "Validation macro IoU",
    xlim = c(0.7, length(x) + 0.3),
    ylim = range(values) + c(-0.006, 0.008),
    main = paste(families[[family]], "checkpoint + voting")
  )
  segments(x, single$mIoU, x, three$mIoU, col = "#999999", lwd = 1.5)
  points(x, three$mIoU, pch = 17, cex = 1.3, col = "#0072B2")
  axis(1, at = x, labels = unname(arm_labels), las = 2)
  text(x - 0.07, single$mIoU, sprintf("%.3f", single$mIoU), pos = 2, cex = 0.72)
  text(x + 0.07, three$mIoU, sprintf("%.3f", three$mIoU), pos = 4, cex = 0.72)
  legend(
    "topleft", legend = c("1 view", "3 views"), pch = c(16, 17),
    col = c("#666666", "#0072B2"), bty = "n"
  )
}

class_names <- list(
  forest = c("Ground", "Low veg", "Trunk", "Branches", "Foliage", "CWD", "Misc"),
  dales = c("Ground", "Vegetation", "Cars", "Trucks", "Power lines", "Fences", "Poles", "Buildings")
)
selected <- c(forest = "rare", dales = "density")
for (family in names(families)) {
  control <- read.csv(file.path(root, family, "arms/control/validation-per-class.csv"))
  candidate <- read.csv(file.path(
    root, family, "arms", selected[[family]], "validation-per-class.csv"
  ))
  delta <- candidate$F1 - control$F1
  colors <- ifelse(delta >= 0, "#0072B2", "#D55E00")
  padding <- max(abs(delta)) * 0.18
  bars <- barplot(
    delta,
    names.arg = class_names[[family]],
    col = colors,
    las = 2,
    ylim = c(min(0, min(delta)) - padding, max(0, max(delta)) + padding),
    ylab = "Change in validation F1",
    main = paste(
      families[[family]], arm_labels[[selected[[family]]]], "minus control"
    )
  )
  abline(h = 0, col = "#333333")
  text(
    bars, delta, sprintf("%+.3f", delta),
    pos = ifelse(delta >= 0, 3, 1), cex = 0.72
  )
}
dev.off()
