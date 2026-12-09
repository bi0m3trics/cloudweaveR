segment_lidar <- function(input, model, output = NULL, device = "cuda", ...) {
  if (is.null(output)) output <- paste0(tools::file_path_sans_ext(input), "_segmented.laz")
  if (file.exists(output)) stop("Choose an unused output path.")
  if (is.character(model)) model <- cloudweaver_load_model(model, device)
  cloudweaver_predict_file(input, model, output, ...)
}

view_lidar <- function(x, field = "pred_label", max_points = 100000L) {
  if (!requireNamespace("rgl", quietly = TRUE)) stop("Install rgl to view point clouds.")
  if (is.character(x)) x <- .cw_read_cloud(x)
  if (!methods::is(x, "LAS")) stop("Supply a LAS object or a readable LAS/LAZ file.")
  if (!field %in% names(x@data) || !is.numeric(x@data[[field]])) stop("Choose a numeric point field.")
  if (length(max_points) != 1L || !is.finite(max_points) || max_points < 1) stop("max_points must be positive.")
  n <- nrow(x@data)
  if (!n) stop("The cloud is empty.")
  i <- unique(round(seq(1, n, length.out = min(n, max_points))))
  value <- x@data[[field]][i]
  colors <- rep("gray65", length(i))
  ok <- is.finite(value)
  if (any(ok)) {
    v <- value[ok]
    if (field %in% c("pred_label", "Classification", "treeID")) {
      keys <- sort(unique(v))
      colors[ok] <- grDevices::hcl.colors(length(keys), "Dynamic")[match(v, keys)]
    } else {
      limits <- if (field == "pred_conf") c(0, 1) else range(v)
      bin <- 1 + round(255 * (v - limits[1]) / max(diff(limits), .Machine$double.eps))
      colors[ok] <- grDevices::colorRampPalette(c("blue", "gray95", "red"))(256)[pmin(256, pmax(1, bin))]
    }
  }
  id <- rgl::open3d(useNULL = TRUE)
  on.exit(rgl::close3d(id), add = TRUE)
  coords <- lapply(c("X", "Y", "Z"), function(k) {
    v <- x@data[[k]][i]
    v - min(v)
  })
  rgl::points3d(coords[[1]], coords[[2]], coords[[3]], color = colors, size = 3)
  rgl::aspect3d("iso")
  rgl::rglwidget()
}
