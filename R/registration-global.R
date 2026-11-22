# Match vertical surfaces across station viewpoints. The search includes independent
# XY translations at every yaw; a median-to-median translation can miss the stand.
.reg_structure_seed <- function(source, target, voxel=.35) {
  n <- 384L
  center <- function(x) apply(x[unique(round(seq(1,nrow(x),length.out=min(20000,nrow(x))))),,drop=FALSE],2,stats::median)
  centers <- lapply(list(source,target),center)
  surfaces <- function(x, origin) {
    x <- sweep(x,2,origin)
    x <- x[abs(x[,1])<40 & abs(x[,2])<40 & abs(x[,3])<25,,drop=FALSE]
    x <- .reg_sample(x,.12,500000L)
    if (nrow(x)<20) stop("Too few points in the common-scale search window.")
    g <- .Call("pn_metric_geometry",x,.55,5L,32L,2L,PACKAGE="cloudweaverR")
    keep <- g[,"GeometryValid"]==1 & abs(g[,"Nz"])<.45 &
      g[,"Sphericity"] < .2*(1-g[,"Linearity"])
    if (sum(keep,na.rm=TRUE)>=max(20L,.015*nrow(x))) return(x[which(keep),,drop=FALSE])
    # Narrow poles sometimes have too few returns per neighborhood for a plane.
    # Use columns occupied at four or more distinct elevations in that case.
    cells <- data.table::data.table(i=floor(x[,1]/voxel),j=floor(x[,2]/voxel),k=floor(x[,3]/.2))
    rows <- cells[,list(rows=if(data.table::uniqueN(k)>=4L) list(.I) else list(integer())),by=list(i,j)]
    x[unlist(rows$rows,use.names=FALSE),,drop=FALSE]
  }
  b <- surfaces(source,centers[[1]])
  a <- surfaces(target,centers[[2]])
  if (min(nrow(a),nrow(b))<20) stop("Insufficient vertical structure for global registration.")
  grid <- function(x,y) {
    ids <- 1L+(round(x/voxel) %% n)+n*(round(y/voxel) %% n)
    matrix(log1p(tabulate(ids,nbins=n*n)),n,n)
  }
  freq <- pmin(0:(n-1L),n-(0:(n-1L)))*2*pi/n
  # Suppress broad scanner-density patterns and retain compact stem outlines.
  hp <- (1-exp(-2*outer(freq^2,freq^2,"+")))^2
  spectrum <- stats::fft(grid(a[,1],a[,2]))*hp
  score <- function(degrees) {
    yaw <- degrees*pi/180
    raster <- grid(cos(yaw)*b[,1]-sin(yaw)*b[,2],sin(yaw)*b[,1]+cos(yaw)*b[,2])
    corr <- Re(stats::fft(spectrum*Conj(stats::fft(raster)),inverse=TRUE))
    i <- which.max(corr)
    shifts <- (arrayInd(i,c(n,n))-1+n/2) %% n-n/2
    c(yaw=yaw,dx=shifts[1]*voxel,dy=shifts[2]*voxel,score=corr[i])
  }
  coarse <- vapply(seq(0,358,2),score,numeric(4))
  best <- which.max(coarse[4,])
  gap <- abs((coarse[1,]-coarse[1,best]+pi) %% (2*pi)-pi)
  ratio <- coarse[4,best]/max(coarse[4,gap>10*pi/180])
  fine <- vapply(coarse[1,best]*180/pi+seq(-2,2,.25),score,numeric(4))
  peak <- fine[,which.max(fine[4,])]
  pose <- .reg_yaw(peak[1])
  pose[1:2,4] <- peak[2:3]
  terrain <- function(x) {
    d <- data.table::data.table(i=floor(x[,1]),j=floor(x[,2]),z=x[,3])
    d[,list(z=as.numeric(stats::quantile(z,.08,names=FALSE))),by=list(i,j)]
  }
  # Use raw terrain, since the vertical-surface selection excludes most ground.
  floor_sample <- function(x,o) sweep(x[seq.int(1,nrow(x),by=max(1L,nrow(x)%/%300000L)),,drop=FALSE],2,o)
  ground <- merge(terrain(.reg_move(floor_sample(source,centers[[1]]),pose)),
                  terrain(floor_sample(target,centers[[2]])),by=c("i","j"))
  if(nrow(ground)<20) stop("Insufficient shared terrain for vertical alignment.")
  pose[3,4] <- stats::median(ground$z.y-ground$z.x)
  pose[1:3,4] <- pose[1:3,4]+centers[[2]]-pose[1:3,1:3]%*%centers[[1]]
  list(transform=pose,peak_ratio=unname(ratio))
}

