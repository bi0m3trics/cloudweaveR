library(cloudweaverR)

set.seed(5)
n <- 1200L
xyz <- cbind(runif(n, -4, 4), runif(n, -4, 4), runif(n, 0, 12))
labels <- sample(0:6, n, replace = TRUE, prob = c(.25, .2, .04, .08, .35, .03, .05))
cell <- list(
  xyz = xyz,
  features = cbind(xyz, xyz[, 3], matrix(runif(n * 3L), ncol = 3L)),
  labels = labels
)
set.seed(8)
rare <- cloudweaverR:::.cloudweaver_rare_core_crop(
  cell, 512L, context_radius = 4, core_radius = 1.5,
  rare_classes = c(2L, 3L, 5L)
)
stopifnot(
  nrow(rare$xyz) == 512L,
  length(rare$supervise) == 512L,
  any(rare$supervise),
  !all(rare$supervise),
  rare$anchor_class %in% c(2L, 3L, 5L)
)

rows <- data.frame(
  plot = rep(paste0("plot-", 1:9), each = 2L),
  points = rep(seq(100, 900, by = 100), each = 2L)
)
fold <- cloudweaverR:::.cloudweaver_plot_folds(rows, 3L, 43L)
stopifnot(
  identical(fold, cloudweaverR:::.cloudweaver_plot_folds(rows, 3L, 43L)),
  length(unique(fold)) == 3L,
  all(vapply(split(fold, rows$plot), function(x) length(unique(x)) == 1L,
             logical(1L)))
)
