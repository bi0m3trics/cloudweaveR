# Unequal footprints, substantial yaw and height offset. An identity or
# centroid-only initialization can superimpose unrelated ground and stems.
if (all(vapply(c("lidR", "data.table", "sf"), requireNamespace, logical(1), quietly=TRUE))) {
  local({
    set.seed(873)
    xy <- matrix(runif(100000,-18,18),ncol=2)
    ground <- function(x,y) .24*x-.16*y+.32*sin(y/3)
    pts <- cbind(xy,ground(xy[,1],xy[,2]),0,0)
    for (i in seq_len(64)) {
      center <- runif(2,-17,17)
      angle <- runif(800,0,2*pi)
      radius <- runif(1,.08,.33)
      height <- runif(800,0,5)
      x <- center[1]+radius*cos(angle)
      y <- center[2]+radius*sin(angle)
      pts <- rbind(pts,cbind(x,y,ground(x,y)+height,2,height))
    }
    yaw <- 36*pi/180
    rotation <- matrix(c(cos(yaw),sin(yaw),-sin(yaw),cos(yaw)),2)
    translation <- c(7.7,-3.8,4.8)
    directory <- tempfile("registration-test-")
    dir.create(directory)
    on.exit(unlink(directory,recursive=TRUE))
    files <- file.path(directory,c("center.las","station.las"))
    for (i in 1:2) {
      origin <- if (i==1) c(0,0) else translation[1:2]
      rows <- which(rowSums(sweep(pts[,1:2],2,origin)^2)<15^2)
      cloud <- pts[sample(rows,as.integer(length(rows)*.85)),,drop=FALSE]
      if (i==2) {
        cloud[,1:2] <- sweep(cloud[,1:2],2,origin) %*% rotation
        cloud[,3] <- cloud[,3]-translation[3]
      }
      d <- data.frame(X=cloud[,1],Y=cloud[,2],Z=cloud[,3],
                      ReturnNumber=1L,NumberOfReturns=1L)
      las <- lidR::LAS(d)
      las <- lidR::add_lasattribute_manual(las,as.integer(cloud[,4]),"pred_label","class","uchar")
      las <- lidR::add_lasattribute_manual(las,cloud[,5],"hag","height","float")
      las <- lidR::add_lasattribute_manual(las,seq_len(nrow(d))/nrow(d),"pred_conf","confidence","float")
      las <- lidR::add_lasattribute_manual(las,as.numeric(cloud[,4]==4),"foliage_prob","foliage probability","float")
      lidR::writeLAS(las,files[i])
    }
    for (mode in c("geometry","semantic")) {
      register <- if (mode=="geometry") cloudweaverR::register_tls_scans else cloudweaverR::register_tls_scans_semantic
      result <- register(files[1],files[2],output=file.path(directory,paste0(mode,".laz")))
      if (mode=="semantic") {
        merged <- lidR::readLAS(result$output)
        for (i in 1:2) {
          source <- lidR::readLAS(files[i])
          for (field in c("pred_label","pred_conf","hag","foliage_prob"))
            stopifnot(identical(merged@data[[field]][merged$PointSourceID==i],source@data[[field]]))
        }
      }
      report <- jsonlite::read_json(result$report)
      pose <- do.call(rbind,lapply(report$scans[[2]]$transform,unlist))
      stopifnot(max(abs(pose[1:2,1:2]-rotation))<.01,
                max(abs(pose[1:3,4]-translation))<.05,
                report$diagnostics$held_out$overlap>.1)
    }
  })
}
