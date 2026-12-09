.reg_xyz <- function(las) as.matrix(las@data[, c("X", "Y", "Z"), with = FALSE])

.reg_index <- function(x) .Call("pn_forest_knn_index", x, PACKAGE = "cloudweaveR")
.reg_nn <- function(index, x) .Call("pn_forest_knn_query_xyz", index, x, 1L, PACKAGE = "cloudweaveR")

.reg_move <- function(x, pose) sweep(x %*% t(pose[1:3, 1:3]), 2, pose[1:3, 4], "+")

.reg_yaw <- function(a) {
  m <- diag(4)
  m[1:2, 1:2] <- matrix(c(cos(a), sin(a), -sin(a), cos(a)), 2)
  m
}

.reg_sample <- function(x, size, limit = 150000L) {
  key <- data.table::as.data.table(floor(x / size))
  ids <- which(!duplicated(key))
  if (length(ids) > limit) ids <- ids[round(seq(1, length(ids), length.out = limit))]
  x[ids, , drop = FALSE]
}

.reg_quality <- function(x, target, index, pose, radius) {
  moved <- .reg_move(x, pose)
  near <- .reg_nn(index, moved)
  d2 <- rowSums((moved - target[near, , drop = FALSE])^2)
  keep <- d2 <= radius^2
  list(transform = pose, overlap = mean(keep), rmse = if (any(keep)) sqrt(mean(d2[keep])) else Inf)
}

.reg_coarse <- function(source, target, index, distance) {
  probe <- source[unique(round(seq(1, nrow(source), length.out = min(20000L, nrow(source))))), , drop = FALSE]
  center <- apply(source, 2, stats::median)
  target_center <- apply(target, 2, stats::median)
  best <- .reg_quality(probe, target, index, diag(4), distance)
  for (angle in seq(0, 345, 15) * pi / 180) {
    pose <- .reg_yaw(angle)
    pose[1:3, 4] <- target_center - pose[1:3, 1:3] %*% center
    q <- .reg_quality(probe, target, index, pose, distance)
    if (q$overlap > best$overlap || (q$overlap == best$overlap && q$rmse < best$rmse)) best <- q
  }
  best$transform
}

.reg_icp <- function(source, target, initial, distance, voxel, upright = FALSE, coarse = FALSE) {
  x <- .reg_sample(source, voxel)
  y <- .reg_sample(target, voxel)
  if (min(nrow(x), nrow(y)) < 20L) stop("At least 20 occupied voxels per scan are required.")
  index <- .reg_index(y)
  pose <- initial
  if (coarse) pose <- .reg_coarse(x, y, index, distance)
  normals <- .Call("pn_metric_geometry", y, max(0.5, 4 * voxel), 3L, 32L, 1L,
                   PACKAGE = "cloudweaveR")
  radii <- sort(unique(c(distance, max(distance/3, 2*voxel), max(0.15, 4*voxel), max(.05, 2*voxel))), decreasing = TRUE)
  for (radius in radii) for (iteration in seq_len(12)) {
    p <- .reg_move(x, pose)
    nearest <- .reg_nn(index, p)
    q <- y[nearest, , drop = FALSE]
    use <- rowSums((p-q)^2) <= radius^2 & normals[nearest, "GeometryValid"] == 1
    if (sum(use) < 20) break
    p <- p[use, , drop = FALSE]
    q <- q[use, , drop = FALSE]
    n <- normals[nearest[use], c("Nx","Ny","Nz"), drop = FALSE]
    residual <- rowSums(n * (p-q))
    pivot <- colMeans(q)
    z <- sweep(p, 2, pivot)
    cross <- z[, c(2,3,1)] * n[, c(3,1,2)] - z[, c(3,1,2)] * n[, c(2,3,1)]
    design <- cbind(if (upright) cross[,3] else cross, n)
    weight <- sqrt(pmin(1, max(1e-6, 1.5 * stats::median(abs(residual))) / pmax(abs(residual), 1e-12)))
    fit <- svd(design * weight)
    valid <- fit$d > max(fit$d) * 1e-10
    if (!any(valid)) break
    delta <- drop(fit$v[,valid,drop=FALSE] %*% (crossprod(fit$u[,valid,drop=FALSE], -residual * weight) / fit$d[valid]))
    if (upright) delta <- c(0, 0, delta)
    spin <- pmax(-.25, pmin(.25, delta[1:3]))
    shift <- pmax(-radius/2, pmin(radius/2, delta[4:6]))
    angle <- sqrt(sum(spin^2))
    update <- diag(4)
    if (angle > 1e-14) {
      axis <- spin / angle
      skew <- matrix(c(0,axis[3],-axis[2],-axis[3],0,axis[1],axis[2],-axis[1],0), 3)
      update[1:3,1:3] <- diag(3) + sin(angle)*skew + (1-cos(angle))*(skew %*% skew)
    }
    update[1:3,4] <- pivot - update[1:3,1:3] %*% pivot + shift
    pose <- update %*% pose
    if (angle < 1e-5 && max(abs(shift)) < 1e-4) break
  }
  .reg_quality(x, y, index, pose, min(radii))
}

.reg_stems <- function(las) {
  d <- las@data
  if (!all(c("pred_label","hag") %in% names(d))) stop("Semantic registration requires forest pred_label and hag.")
  stems <- d[which(d$pred_label == 2 & is.finite(d$hag) & d$hag >= .5 & d$hag <= 3),
             c("X","Y","Z","hag"), with = FALSE]
  if (!nrow(stems)) stop("No eligible bole points.")
  # Collapse dense returns in XY before finding connected bole cross sections.
  cells <- stems[, list(x = mean(X), y = mean(Y), count = length(X), low = min(hag),
                        high = max(hag), ground = stats::median(Z-hag)),
                 by = list(ix = floor(X/.10), iy = floor(Y/.10))]
  points <- sf::st_as_sf(as.data.frame(cells[, c("x","y"), with=FALSE]), coords=c("x","y"))
  neighbors <- sf::st_intersects(sf::st_buffer(points, .4), points)
  groups <- integer(nrow(cells))
  for (i in seq_len(nrow(cells))) {
    if (groups[i]) next
    queue <- i
    groups[i] <- i
    while (length(queue)) {
      next_ids <- unique(unlist(neighbors[queue], use.names=FALSE))
      queue <- next_ids[groups[next_ids] == 0L]
      groups[queue] <- i
    }
  }
  centers <- cells[, list(X = stats::weighted.mean(x,count), Y = stats::weighted.mean(y,count),
                          Z = stats::median(ground), n = sum(count), span = max(high)-min(low)), by=groups]
  centers <- centers[centers$n >= 5 & centers$span >= .5, c("X","Y","Z"), with=FALSE]
  if (nrow(centers) < 5) stop("At least five measurable boles are required per scan.")
  as.matrix(centers)
}

.reg_semantic_seed <- function(ref, moving) {
  a <- .reg_stems(ref)
  b <- .reg_stems(moving)
  flat <- function(x) cbind(x[,1:2,drop=FALSE], 0)
  target <- flat(a)
  index <- .reg_index(target)
  # Match short inter-stem distance signatures, then score rigid pair hypotheses.
  k <- min(8L, nrow(a)-1L, nrow(b)-1L)
  signature <- function(x) {
    xy <- flat(x)
    idx <- .reg_index(xy)
    t(vapply(seq_len(nrow(x)), function(i) {
      near <- .Call("pn_forest_knn_query",idx,i,k+1L,PACKAGE="cloudweaveR")
      sort(sqrt(rowSums(sweep(xy[near,,drop=FALSE],2,xy[i,])^2)))[-1]
    }, numeric(k)))
  }
  da <- signature(a)
  db <- signature(b)
  matches <- vapply(seq_len(nrow(b)), function(i) which.min(rowSums(sweep(da,2,db[i,])^2)), integer(1))
  errors <- rowSums((da[matches,,drop=FALSE]-db)^2)
  candidates <- utils::head(order(errors), 48L)
  best <- NULL
  evaluate <- function(pose) {
    moved <- .reg_move(b, pose)
    near <- .reg_nn(index, flat(moved))
    d <- rowSums((moved[,1:2]-a[near,1:2])^2)
    inliers <- order(d)
    inliers <- inliers[d[inliers] <= .75^2 & !duplicated(near[inliers])]
    n <- length(inliers)
    if (n < 5) return(NULL)
    pose[3,4] <- stats::median(a[near[inliers],3] - b[inliers,3])
    list(transform=pose, matches=n, error=mean(d[inliers]))
  }
  best <- evaluate(diag(4))
  for (pair in utils::combn(candidates, 2, simplify=FALSE)) {
    ids <- matches[pair]
    if (ids[1] == ids[2]) next
    ab <- a[ids[2],1:2]-a[ids[1],1:2]
    bb <- b[pair[2],1:2]-b[pair[1],1:2]
    if (abs(sqrt(sum(ab^2))-sqrt(sum(bb^2))) > 1) next
    pose <- .reg_yaw(atan2(ab[2],ab[1])-atan2(bb[2],bb[1]))
    pose[1:2,4] <- a[ids[1],1:2] - pose[1:2,1:2] %*% b[pair[1],1:2]
    q <- evaluate(pose)
    if (!is.null(q) && (is.null(best) || q$matches > best$matches ||
        (q$matches == best$matches && q$error < best$error))) best <- q
  }
  if (is.null(best)) stop("Insufficient matching boles.")
  best
}


.reg_read <- function(path) {
  las <- .cw_read_cloud(path)
  if (is.null(las) || nrow(las@data) < 20) stop("Too few readable points in ", path)
  las
}

.reg_classify_scan <- function(scan, model, ...) {
  tagged <- scan
  tagged@data <- data.table::copy(scan@data)
  tagged@data[[".cw_registration_row"]] <- seq_len(nrow(tagged@data))
  classified <- cloudweaver_segment(tagged, model=model, output=NULL, ...)
  ids <- classified@data[[".cw_registration_row"]]
  if (length(ids)!=nrow(classified@data) || anyNA(ids) || anyDuplicated(ids) ||
      any(ids<1L | ids>nrow(scan@data))) stop("Invalid semantic source-row mapping.")
  result <- scan
  result@data <- data.table::copy(scan@data)
  for (field in c("pred_label","pred_conf","hag","foliage_prob")) {
    if (!field %in% names(classified@data)) stop("Missing prediction field: ",field)
    if (field %in% names(result@data)) result <- lidR::remove_lasattribute(result,field)
    label <- field=="pred_label"
    values <- if (label) rep.int(255L,nrow(result@data)) else rep.int(-9999,nrow(result@data))
    values[ids] <- classified@data[[field]]
    result <- lidR::add_lasattribute_manual(result,values,field,field,
      if (label) "uchar" else "float", NA_value=if (label) 255L else -9999)
  }
  result
}

.reg_run <- function(reference, tobealigned, output, semantic, model, device,
                     distance, voxel, min_overlap, ...) {
  if (!all(vapply(list(reference, tobealigned), function(x)
    is.character(x) && length(x)==1L && !is.na(x) && nzchar(x), logical(1))))
    stop("Provide two point-cloud paths.")
  .cw_input_ext(c(reference,tobealigned))
  files <- normalizePath(c(reference, tobealigned), winslash="/", mustWork=TRUE)
  if (files[1] == files[2]) stop("The two scans must be distinct.")
  if (is.null(output)) output <- paste0(tools::file_path_sans_ext(files[2]), "_registered.laz")
  if (length(output)!=1L || !grepl("[.]la[sz]$", output, ignore.case=TRUE)) stop("Expected a LAS/LAZ output.")
  output <- file.path(normalizePath(dirname(output), winslash="/", mustWork=TRUE), basename(output))
  report <- paste0(tools::file_path_sans_ext(output), "_registration.json")
  if (any(file.exists(c(output, report)))) stop("Choose an unused output and report name.")
  if (!all(vapply(list(distance, voxel, min_overlap), function(x)
    is.numeric(x) && length(x)==1L && is.finite(x) && x>0, logical(1))) || min_overlap>1)
    stop("Check distance, voxel size and overlap controls.")
  scans <- lapply(files, .reg_read)
  crs <- lapply(scans, sf::st_crs)
  if (!is.na(crs[[1]]) && !is.na(crs[[2]]) && crs[[1]] != crs[[2]]) stop("Scan coordinate systems differ.")
  xyz <- lapply(scans, .reg_xyz)
  # Interleaved 5-cm cells provide separate returns for registration diagnostics.
  holdout <- function(x) (floor(x[,1]*20)+3*floor(x[,2]*20)+5*floor(x[,3]*20)) %% 7 == 0
  withheld <- lapply(xyz,holdout)
  fit <- Map(function(x,h) x[!h,,drop=FALSE],xyz,withheld)
  structure_seed <- .reg_structure_seed(fit[[2]],fit[[1]])
  if (!is.finite(structure_seed$peak_ratio) || structure_seed$peak_ratio < 1.2)
    stop("Ambiguous global alignment: competing rotations have similar structural support.")
  chosen <- "geometry"
  diagnostics <- NULL
  if (semantic) {
    labeled <- scans
    if (!is.null(model)) {
      if (is.character(model)) model <- cloudweaver_load_model(model, device)
      if (!identical(model$config$family, "forest_tls_mls")) stop("Use a forest TLS/MLS model.")
      scans <- lapply(scans, .reg_classify_scan, model=model, ...)
      labeled <- scans
    }
    labeled <- lapply(labeled,function(s) lidR::filter_poi(s, !holdout(cbind(X,Y,Z))))
    stem_seed <- tryCatch(.reg_semantic_seed(labeled[[1]], labeled[[2]]),error=function(e) list(error=conditionMessage(e)))
    seed <- structure_seed
    # A repeated stand can produce numerous plausible but unrelated stem pairs.
    # Check an independent structure estimate before using a stem-derived pose.
    pivot <- matrix(colMeans(fit[[2]]),1)
    if (!is.null(stem_seed$transform) &&
        max(abs(stem_seed$transform[1:3,1:3]-seed$transform[1:3,1:3])) < .08 &&
        max(abs(.reg_move(pivot,stem_seed$transform)-.reg_move(pivot,seed$transform))) < .8)
      seed <- stem_seed
    ground <- lapply(labeled, function(s) {
      pts <- .reg_xyz(s)[which(s$pred_label == 0),,drop=FALSE]
      .reg_sample(pts, 1)
    })
    if (min(vapply(ground,nrow,integer(1))) < 20) stop("Insufficient class-0 ground support.")
    ground_fit <- .reg_quality(ground[[2]], ground[[1]], .reg_index(ground[[1]]), seed$transform, 1.5)
    if (ground_fit$overlap < .05) stop("Bole alignment lacks ground support.")
    usable <- lapply(labeled, function(s) .reg_xyz(s)[which(s$pred_label %in% c(0,2)),,drop=FALSE])
    local <- .reg_icp(usable[[2]], usable[[1]], seed$transform, 1.5, .2, upright=TRUE)
    start <- if (local$overlap >= .05) local$transform else seed$transform
    fixed <- .reg_sample(fit[[1]], .1)
    baseline <- .reg_quality(.reg_sample(fit[[2]], .1), fixed, .reg_index(fixed), start, .2)
    fine <- .reg_icp(fit[[2]], fit[[1]], start, .75, .1)
    accept <- fine$overlap >= max(.05,baseline$overlap-.02) && fine$rmse <= baseline$rmse*1.05
    chosen <- if (accept) "fine" else if (local$overlap >= .05) "local" else "global"
    result <- if (accept) fine else baseline
    diagnostics <- list(structure=structure_seed, stems=stem_seed, global=seed, ground=ground_fit, local=local, baseline=baseline, fine=fine)
  } else {
    rough <- .reg_icp(fit[[2]], fit[[1]], structure_seed$transform, min(2,distance),voxel)
    result <- .reg_icp(fit[[2]],fit[[1]],rough$transform,min(.75,distance),min(.1,voxel))
    diagnostics <- list(structure=structure_seed,rough=rough)
  }
  if (result$overlap < min_overlap) stop("Insufficient overlap for registration.")
  if (max(abs(structure_seed$transform[1:3,1:3]-result$transform[1:3,1:3])) > .12)
    stop("Local refinement diverged from the global orientation.")
  check <- lapply(seq_along(xyz),function(i) .reg_sample(xyz[[i]][withheld[[i]],,drop=FALSE],.10,250000L))
  diagnostics$held_out <- .reg_quality(check[[2]],check[[1]],.reg_index(check[[1]]),result$transform,.15)
  diagnostics$held_out$radius_m <- .15
  diagnostics$held_out$points <- nrow(check[[2]])
  if (diagnostics$held_out$overlap < min_overlap) stop("Insufficient held-out overlap at 15 cm.")
  moved <- .reg_move(xyz[[2]], result$transform)
  # Construct a common LAS schema explicitly for scans with different point formats.
  common <- intersect(names(scans[[1]]@data), names(scans[[2]]@data))
  fields <- intersect(c("X","Y","Z","Intensity","ReturnNumber","NumberOfReturns",
                        "Classification","R","G","B","gpstime"), common)
  tables <- lapply(seq_along(scans), function(i) {
    tab <- data.table::copy(scans[[i]]@data[, fields, with=FALSE])
    if (i == 2L) for (j in 1:3) data.table::set(tab, j=c("X","Y","Z")[j], value=moved[,j])
    tab$PointSourceID <- rep.int(i,nrow(tab))
    tab
  })
  merged <- lidR::LAS(data.table::rbindlist(tables), crs=crs[[1]])
  for (field in intersect(c("pred_label","pred_conf","hag","foliage_prob"),common)) {
    values <- unlist(lapply(scans,function(s) s@data[[field]]),use.names=FALSE)
    merged <- lidR::add_lasattribute_manual(merged,values,field,field,
      if (field=="pred_label") "uchar" else "float", NA_value=if (field=="pred_label") 255L else -9999)
  }
  tmp <- tempfile("registration-", tmpdir=dirname(output),fileext=paste0(".",tools::file_ext(output)))
  log <- tempfile("registration-", tmpdir=dirname(output),fileext=".json")
  on.exit(unlink(c(tmp,log)),add=TRUE)
  lidR::writeLAS(merged,tmp,index=FALSE)
  result$status <- "registered"
  result$input <- files[2]
  details <- list(output=output, source_files=files, anchor_index=1L, chosen_stage=chosen,
    scans=list(list(input=files[1],status="anchor",transform=diag(4)),result), diagnostics=diagnostics)
  jsonlite::write_json(details,log,auto_unbox=TRUE,digits=NA,pretty=TRUE)
  if (!file.copy(log,report)) stop("Could not publish registration report.")
  if (!file.copy(tmp,output)) {
    unlink(report)
    stop("Could not publish registered scan.")
  }
  invisible(list(output=output,report=report))
}

register_tls_scans <- function(reference, tobealigned, output=NULL, max_distance=10,
    voxel_size=.2, min_overlap=.05, python=NULL) {
  .reg_run(reference,tobealigned,output,FALSE,NULL,NULL,max_distance,voxel_size,min_overlap)
}

register_tls_scans_semantic <- function(reference, tobealigned, model=NULL, output=NULL,
    device="cuda", python=NULL, ...) {
  .reg_run(reference,tobealigned,output,TRUE,model,device,.75,.1,.05,...)
}
