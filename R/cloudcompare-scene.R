# Create a self-contained CloudCompare scene in the survey coordinate frame.
.cw_measure_scene <- function(cloud, trees, planes, output, exe) {
  work <- tempfile(".cw-scene-",tmpdir=dirname(output))
  dir.create(work)
  on.exit(unlink(work,recursive=TRUE))
  args <- c("-O","-GLOBAL_SHIFT","AUTO",normalizePath(cloud,winslash="/"))
  if (nrow(trees)) {
    angle <- seq(0,2*pi,length.out=97L)[-97L]
    bands <- labels <- vector("list",nrow(trees))
    for (i in seq_len(nrow(trees))) {
      center <- as.numeric(planes[i,c("x","y","z")])
      axis <- as.numeric(planes[i,c("nx","ny","nz")])
      axis <- axis/sqrt(sum(axis^2))
      u <- diag(3)[,which.min(abs(axis))]
      u <- u-axis*sum(axis*u)
      u <- u/sqrt(sum(u^2))
      v <- c(axis[2]*u[3]-axis[3]*u[2],axis[3]*u[1]-axis[1]*u[3],axis[1]*u[2]-axis[2]*u[1])
      radius <- trees$dbh_m[i]/2
      ring <- radius*(outer(cos(angle),u)+outer(sin(angle),v))
      offsets <- c(-.01,0,.01)
      xyz <- do.call(rbind,lapply(offsets,function(h)sweep(ring,2,center+h*axis,"+")))
      bands[[i]] <- data.frame(xyz,treeID=trees$treeID[i],dbh_cm=100*trees$dbh_m[i])
      anchor <- center+(radius+.04)*u
      labels[[i]] <- sprintf("%.8f %.8f %.8f %d 1 %.3f Tree_%d_DBH_%.1fcm",
        anchor[1],anchor[2],anchor[3],trees$treeID[i],100*trees$dbh_m[i],trees$treeID[i],100*trees$dbh_m[i])
    }
    band <- file.path(work,"DBH_bands.ply")
    points <- do.call(rbind,bands)
    writeLines(c("ply","format ascii 1.0",paste("element vertex",nrow(points)),
      "property double x","property double y","property double z","property int treeID",
      "property float dbh_cm","end_header"),band)
    data.table::fwrite(points,band,sep=" ",append=TRUE,col.names=FALSE)
    writeLines(unlist(labels),file.path(work,"DBH_labels.asc"))
    args <- c(args,"-O","-GLOBAL_SHIFT","FIRST","DBH_bands.ply",
             "-O","-GLOBAL_SHIFT","FIRST","DBH_labels.asc")
  }
  .cw_run_cc(exe,work,c(args,"-C_EXPORT_FMT","BIN","-SAVE_CLOUDS","ALL_AT_ONCE",
                          "FILE","scene.bin"),"scene.bin")
  if (!file.rename(file.path(work,"scene.bin"),output)) stop("Could not publish CloudCompare scene.")
}

.cw_inventory_scene <- function(inventory,cloud,output,exe) {
  trees <- inventory$trees
  if (nrow(trees)) {
    ids <- vapply(inventory$qsf,function(q)as.integer(arbor::qsm_treeid(q)),integer(1))
    matched <- match(trees$treeID,ids)
    if (anyNA(matched)) stop("An accepted tree has no matching breast-height plane.")
    planes <- do.call(rbind,lapply(seq_along(matched),function(i)
      arbor::qsm_dbh(inventory$qsf[[matched[i]]],bh=trees$dbh_height_m[i])))
  } else planes <- NULL
  .cw_measure_scene(cloud,trees,planes,output,exe)
}
