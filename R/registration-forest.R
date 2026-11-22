# Features in the reference coordinate frame; station-specific surface arcs are fitted separately.
.reg_forest_features <- function(x, ground_only=FALSE) {
  d <- data.table::as.data.table(x)
  data.table::setnames(d,c("X","Y","Z"))
  ground <- d[,list(z=as.numeric(stats::quantile(Z,.03)),n=.N),by=list(i=floor(X),j=floor(Y))]
  ground <- ground[n>=12]
  if (ground_only) return(list(ground=ground))

  d[,c("i","j"):=list(floor(X),floor(Y))]
  d[ground,on=c("i","j"),hag:=Z-i.z]
  # Horizontal slices at common absolute elevations avoid mismatching two terrain estimates.
  slices <- d[hag>.65 & hag<4.5 & abs(Z-round(Z))<.18,
    list(x=mean(X),y=mean(Y)),by=list(h=round(Z),u=floor(X/.04),v=floor(Y/.04))]
  fits <- lapply(split(slices,slices$h),function(sl) {
    # Label contiguous XY returns at 12 cm resolution.
    g <- unique(sl[,list(i=floor(x/.12),j=floor(y/.12))])
    lo <- c(min(g$i),min(g$j))
    nx <- max(g$i)-lo[1]+3L; ny <- max(g$j)-lo[2]+3L
    if(nx*ny>1e7) stop("Partition the registration footprint before fitting stems.")
    ids <- as.integer(g$i-lo[1]+2L+nx*(g$j-lo[2]+1L))
    tags <- integer(nx*ny+2L*nx); tags[ids] <- -1L
    steps <- c(-nx-1,-nx,-nx+1,-1,1,nx-1,nx,nx+1)
    for (id in ids) {
      if(tags[id]!=-1L) next
      front <- id; tags[id] <- id
      while(length(front)) {
        adjacent <- unique(as.vector(outer(front,steps,"+")))
        front <- adjacent[tags[adjacent]==-1L]
        tags[front] <- id
      }
    }
    groups <- tags[as.integer(floor(sl$x/.12)-lo[1]+2L+nx*(floor(sl$y/.12)-lo[2]+1L))]
    sl[, {
      xy <- cbind(x,y)
      ans <- NULL
      if (.N>=7 && max(diff(range(x)),diff(range(y)))<1.25) {
        center <- colMeans(xy); v <- sweep(xy,2,center)
        fit <- stats::lm.fit(cbind(2*v,1),rowSums(v*v))$coefficients
        if(all(is.finite(fit))) {
          radius <- sqrt(rowSums(sweep(v,2,fit[1:2])^2)); r <- stats::median(radius)
          if(r>.05 && r<.65 && stats::quantile(abs(radius-r),.8)<.028 &&
             max(diff(range(x)),diff(range(y)))>r) ans <- list(X=center[1]+fit[1],Y=center[2]+fit[2],Z=h[1],r=r)
        }
      }
      ans
    },by=groups]
  })
  list(stems=data.table::rbindlist(fits,fill=TRUE),ground=ground)
}

.reg_refine_forest <- function(a,b) {
  # Keep one-to-one matches at common elevations and with compatible fitted radii.
  ta <- a$stems; tb <- b$stems
  if(min(nrow(ta),nrow(tb))<3) stop("Too few fitted trunk sections.")
  ij <- .reg_nn(.reg_index(as.matrix(ta[,.(X,Y,Z)])),as.matrix(tb[,.(X,Y,Z)]))
  pairs <- data.table::data.table(x=tb$X,y=tb$Y,dx=ta$X[ij]-tb$X,dy=ta$Y[ij]-tb$Y,
    same=ta$Z[ij]==tb$Z & abs(ta$r[ij]-tb$r)<.09,id=ij)
  pairs <- pairs[same & dx^2+dy^2<.30^2][order(dx^2+dy^2)]
  pairs <- pairs[!duplicated(id)]
  # Reserve entire 4 m reference-frame blocks across all elevations for validation.
  reserved <- function(x,y) (floor(x/4)+3*floor(y/4)) %% 4==0
  pairs[,test:=reserved(x+dx,y+dy)]
  gr <- merge(a$ground,b$ground,by=c("i","j"),suffixes=c(".a",".b"))
  gr <- gr[abs(z.a-z.b)<.6]
  gr[,test:=reserved(i+.5,j+.5)]
  t <- pairs[test==FALSE]
  if(nrow(t)<3 || nrow(gr[test==FALSE])<12) stop("Insufficient trunk or terrain support.")
  robust <- function(A,y) {
    w <- rep(1,length(y))
    for(k in 1:5) {
      par <- stats::lm.wfit(A,y,w)$coefficients
      if(anyNA(par)) stop("Degenerate registration constraints.")
      residual <- drop(y-A%*%par)
      w <- pmin(1,.035/pmax(abs(residual),1e-8))
    }
    par
  }
  pivot <- c(mean(t$x),mean(t$y))
  horiz <- robust(rbind(cbind(1,0,-(t$y-pivot[2])),cbind(0,1,t$x-pivot[1])),c(t$dx,t$dy))
  pose <- .reg_yaw(horiz[3]);pose[1:2,4] <- pivot-pose[1:2,1:2]%*%pivot+horiz[1:2]
  pose[3,4] <- stats::median(gr$z.a[!gr$test]-gr$z.b[!gr$test])
  if(max(abs(horiz[1:2]))>.25 || abs(horiz[3])>.035) stop("Trunk refinement exceeds local correction limits.")
  list(transform=pose,sections=pairs,ground=gr)
}

register_forest_refinement <- function(reference, baseline, output, cache) {
  if (!grepl("[.]la[sz]$",output,ignore.case=TRUE) || file.exists(output))
    stop("Choose a new LAS or LAZ output.")
  if (normalizePath(cache,mustWork=FALSE) %in% normalizePath(c(reference,baseline,output),mustWork=FALSE))
    stop("Choose a separate reference cache path.")
  report <- paste0(tools::file_path_sans_ext(baseline),"_registration.json")
  if (file.exists(report)) {
    anchor <- jsonlite::read_json(report)$source_files[[1]]
    if (!identical(normalizePath(reference),normalizePath(anchor)))
      stop("The supplied reference differs from the baseline registration anchor.")
  }
  key <- list(version=1L,path=normalizePath(reference),size=file.size(reference),mtime=file.mtime(reference))
  stored <- if(file.exists(cache)) readRDS(cache)
  hit <- identical(stored$key,key)
  if(!hit) {
    stored <- list(key=key,features=.reg_forest_features(.reg_xyz(.reg_read(reference))))
    tmp <- tempfile(tmpdir=dirname(cache));on.exit(unlink(tmp),add=TRUE)
    saveRDS(stored,tmp);if(!file.rename(tmp,cache)) stop("Could not save reference cache.")
  }
  las <- .reg_read(baseline)
  ids <- which(las$PointSourceID==2L)
  if(!length(ids)) stop("Baseline must contain moving points with PointSourceID 2.")
  xyz <- as.matrix(las@data[ids,c("X","Y","Z"),with=FALSE])
  b <- .reg_forest_features(xyz, ground_only=TRUE)
  b$stems <- .reg_match_sections(stored$features$stems,xyz)
  fit <- .reg_refine_forest(stored$features,b)
  moved <- .reg_move(xyz,fit$transform)
  for(j in 1:3) data.table::set(las@data,i=ids,j=c("X","Y","Z")[j],value=moved[,j])
  las <- lidR::las_update(las)
  tmp_output <- tempfile(tmpdir=dirname(output),fileext=paste0(".",tools::file_ext(output)))
  on.exit(unlink(tmp_output),add=TRUE)
  lidR::writeLAS(las,tmp_output,index=FALSE)
  if (!file.rename(tmp_output,output)) stop("Could not publish the refined scan.")
  fit$cache_hit <- hit
  fit
}
.reg_match_sections <- function(centers,xyz) {
  # Search a local window for each reference section, fitting the visible arc.
  d <- data.table::as.data.table(xyz);data.table::setnames(d,c("X","Y","Z"))
  d <- d[abs(Z-round(Z))<.18,.(X=mean(X),Y=mean(Y)),by=.(Z=round(Z),ix=floor(X/.025),iy=floor(Y/.025))]
  d[,c("cx","cy"):=list(floor(X),floor(Y))];data.table::setkeyv(d,c("Z","cx","cy"))
  ans <- lapply(seq_len(nrow(centers)),function(i) {
    ref <- centers[i]; x <- ref$X; y <- ref$Y; r <- ref$r
    keys <- data.table::CJ(Z=ref$Z,cx=seq(floor(x-r-.23),floor(x+r+.23)),cy=seq(floor(y-r-.23),floor(y+r+.23)))
    pts <- d[keys,nomatch=0L]
    v <- cbind(pts$X-x,pts$Y-y)
    v <- v[abs(sqrt(rowSums(v^2))-r)<.14,,drop=FALSE]
    if(nrow(v)<8) return(NULL)
    # Vote with radius-constrained circles, then refine the most supported center.
    shifts <- expand.grid(dx=seq(-.12,.12,.03),dy=seq(-.12,.12,.03))
    support <- vapply(seq_len(nrow(shifts)),function(j)sum(abs(sqrt((v[,1]-shifts$dx[j])^2+(v[,2]-shifts$dy[j])^2)-r)<.025),integer(1))
    off <- as.numeric(shifts[which.max(support),]); p <- sweep(v,2,off)
    good <- abs(sqrt(rowSums(p*p))-r)<.03
    if(sum(good)<8 || length(unique(round(atan2(p[good,2],p[good,1])*12/pi)))<5) return(NULL)
    fit <- stats::optim(off,function(o) sum((sqrt(rowSums(sweep(v[good,,drop=FALSE],2,o)^2))-r)^2))
    data.table::data.table(X=x+fit$par[1],Y=y+fit$par[2],Z=ref$Z,r=r)
  })
  data.table::rbindlist(ans)
}

