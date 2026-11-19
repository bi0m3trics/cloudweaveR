#!/usr/bin/env Rscript

root <- normalizePath(if (dir.exists("docs")) "." else "..", winslash = "/")
output <- file.path(root, "docs", "figures")
dir.create(output, recursive = TRUE, showWarnings = FALSE)
comparison_path <- file.path(output, "model-comparison.png")
class_path <- file.path(output, "class-performance.png")

blue <- "#2166AC"
blue_light <- "#67A9CF"
gray <- "#8C8C8C"
gray_light <- "#C7C7C7"
orange <- "#D6604D"
green <- "#4D9221"
ink <- "#202124"
grid <- "#DEDEDE"

open_figure <- function(path) {
  grDevices::png(path, width = 2400, height = 1500, res = 220,
                 type = "cairo-png", bg = "white")
}

label_bars <- function(positions, values, digits = 3L) {
  text(positions, values + 0.025, formatC(values, format = "f", digits = digits),
       cex = 0.82, col = ink, xpd = NA)
}

# Figure 1: matched-crop checkpoint comparisons.
comparison_path <- file.path(output, "checkpoint-comparison.png")
open_figure(comparison_path)
par(mfrow = c(1, 2), mar = c(5.0, 4.2, 3.2, 0.8), oma = c(2.2, 0, 2.0, 0),
    family = "sans", las = 1, fg = ink, col.axis = ink, col.lab = ink)

forest <- rbind(
  "Legacy ScanSect\n2,000 epochs" = c(Accuracy = 0.7458679, `Macro F1` = 0.6811727,
                                      mIoU = 0.5394344),
  "cloudweaverR\nepoch 83" = c(Accuracy = 0.5838654, `Macro F1` = 0.4075731,
                                mIoU = 0.2845863)
)
bp <- barplot(forest, beside = TRUE, ylim = c(0, 0.86), col = c(gray, blue),
              border = NA, ylab = "Score", main = "A  Forest TLS/MLS",
              cex.names = 0.95)
abline(h = seq(0, 0.8, 0.2), col = grid, lwd = 0.8)
axis(2, at = seq(0, 0.8, 0.2), labels = sprintf("%.1f", seq(0, 0.8, 0.2)))
label_bars(bp, forest)
legend("topright", legend = rownames(forest), fill = c(gray, blue), border = NA,
       bty = "n", cex = 0.82, inset = 0.01)
mtext("Same 240 legacy-policy crops", side = 1, line = 3.5, cex = 0.78,
      col = "#555555")

dales <- rbind(
  raw9 = c(Accuracy = 0.8479271, `Macro F1` = 0.4139433, mIoU = 0.3545029),
  voxel9 = c(Accuracy = 0.8663483, `Macro F1` = 0.4440461, mIoU = 0.3834174),
  shape12 = c(Accuracy = 0.8555717, `Macro F1` = 0.4267021, mIoU = 0.3652485),
  "eigen13\nepoch 91" = c(Accuracy = 0.8795547, `Macro F1` = 0.4697809,
                           mIoU = 0.4067245)
)
bp <- barplot(dales, beside = TRUE, ylim = c(0, 0.98),
              col = c(gray_light, gray, blue_light, blue), border = NA,
              ylab = "Score", main = "B  DALES ALS", cex.names = 0.95)
abline(h = seq(0, 0.8, 0.2), col = grid, lwd = 0.8)
axis(2, at = seq(0, 0.8, 0.2), labels = sprintf("%.1f", seq(0, 0.8, 0.2)))
label_bars(bp, dales)
legend("topright", legend = rownames(dales),
       fill = c(gray_light, gray, blue_light, blue), border = NA,
       bty = "n", cex = 0.78, inset = 0.01)
mtext("Same 64 fixed crops from one test tile", side = 1, line = 3.5,
      cex = 0.78, col = "#555555")

mtext("Selected checkpoints compared with prior models", outer = TRUE,
      side = 3, line = 0.4, cex = 1.25, font = 2, col = ink)
mtext("Higher is better; test protocols are matched within each panel, not between panels",
      outer = TRUE, side = 1, line = 0.4, cex = 0.82, col = "#555555")
dev.off()

# Figure 2: per-class F1 and support for the two selected checkpoints.
class_path <- file.path(output, "selected-checkpoint-class-performance.png")
open_figure(class_path)
par(mfrow = c(1, 2), mar = c(4.5, 8.3, 3.2, 1.0), oma = c(2.1, 0, 2.0, 0),
    family = "sans", las = 1, fg = ink, col.axis = ink, col.lab = ink)

class_panel <- function(labels, f1, support, macro, title) {
  order <- rev(seq_along(labels))
  values <- f1[order]
  names <- labels[order]
  counts <- support[order]
  colors <- ifelse(values >= 0.65, green, ifelse(values >= 0.30, blue_light, orange))
  positions <- barplot(values, horiz = TRUE, names.arg = names, xlim = c(0, 1.52),
                       col = colors, border = NA, xlab = "F1 score", main = title,
                       cex.names = 0.82)
  abline(v = seq(0, 1, 0.2), col = grid, lwd = 0.8)
  abline(v = macro, col = blue, lty = 2, lwd = 1.6)
  axis(1, at = seq(0, 1, 0.2), labels = sprintf("%.1f", seq(0, 1, 0.2)))
  text(pmax(values + 0.025, 0.025), positions,
       sprintf("%.3f  (n=%s)", values, format(counts, big.mark = ",", scientific = FALSE)),
       pos = 4, cex = 0.70, col = ink, xpd = NA)
  legend("bottomright", legend = sprintf("Macro F1 = %.3f", macro),
         lty = 2, lwd = 1.6, col = blue, bty = "n", cex = 0.78)
}

class_panel(
  c("Ground", "Low vegetation", "Tree trunk", "Tree branches", "Tree foliage",
    "Coarse woody debris", "Miscellaneous / other"),
  c(0.2451873, 0.6967934, 0.2785294, 0.3502503, 0.6034262, 0.0035477,
    0.6752771),
  c(63540, 834267, 228305, 626310, 1025642, 107195, 1046901),
  0.4075731, "A  Forest epoch 83"
)

class_panel(
  c("Ground", "Vegetation", "Cars", "Trucks", "Power lines", "Fences", "Poles",
    "Buildings"),
  c(0.9223401, 0.8995886, 0.7353339, 0, 0.0082744, 0.2873945, 0, 0.9053154),
  c(116346, 75411, 1953, 0, 38, 889, 5, 67502),
  0.4697809, "B  DALES epoch 91"
)

mtext("Per-class performance of the selected checkpoints", outer = TRUE,
      side = 3, line = 0.4, cex = 1.25, font = 2, col = ink)
mtext("Labels show F1 and scored support; dashed line is the macro F1",
      outer = TRUE, side = 1, line = 0.35, cex = 0.82, col = "#555555")
dev.off()

cat(normalizePath(comparison_path, winslash = "/"), "\n")
cat(normalizePath(class_path, winslash = "/"), "\n")
