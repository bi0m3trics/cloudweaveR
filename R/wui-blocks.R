# The checkpoint opts into the same core/context setup used in DALES evaluation.
.cloudweaver_uses_wui_blocks <- function(config) {
  identical(config$family, "wui_als") &&
    identical(config$feature_schema$names, c("X", "Y", "Z")) &&
    identical(config$experiment$block_m, 50) &&
    identical(config$experiment$voxel_m, .15)
}

.cloudweaver_segment_wui_blocks <- function(las, model, output, threads, max_points) {
  .cloudweaver_require_las(las)
  n <- nrow(las@data)
  if (n > max_points) stop("LAS exceeds max_points")
  if (any(c("pred_label","pred_conf") %in% names(las@data))) stop("Remove existing prediction attributes first")
  if (!is.null(output) && (file.exists(output) || !grepl("[.]la[sz]$", output, ignore.case=TRUE)))
    stop("Output must be a new LAS or LAZ file")

  xyz <- as.matrix(las@data[, c("X","Y","Z"), with=FALSE])
  xy <- sweep(xyz[,1:2,drop=FALSE], 2, apply(xyz[,1:2,drop=FALSE], 2, min))
  cell <- floor(xy / 50)
  key <- function(x,y) paste(x,y,sep=":")
  groups <- split(seq_len(n), key(cell[,1],cell[,2]))
  labels <- integer(n)
  confidence <- numeric(n)
  had_seed <- exists(".Random.seed", envir=.GlobalEnv, inherits=FALSE)
  if (had_seed) saved_seed <- get(".Random.seed", envir=.GlobalEnv)
  on.exit(if(had_seed) assign(".Random.seed",saved_seed,envir=.GlobalEnv) else
    rm(".Random.seed",envir=.GlobalEnv), add=TRUE)
  set.seed(42L)
  select <- function(points, center, cap) {
    if (!nrow(points)) return(integer())
    grid <- floor(sweep(points,2,center)/.15)
    rows <- which(!duplicated(as.data.frame(grid)))
    if (length(rows)>cap) rows <- sample(rows, cap)
    rows
  }

  for (rows in groups) {
    block <- cell[rows[1L],]
    core <- xyz[rows,,drop=FALSE]
    center <- colMeans(core)
    reps <- core[select(core,center,6144L),,drop=FALSE]
    offsets <- expand.grid(x=-1:1,y=-1:1)
    offsets <- offsets[offsets$x!=0 | offsets$y!=0,]
    neighbors <- unlist(groups[key(block[1]+offsets$x,block[2]+offsets$y)],use.names=FALSE)
    lo <- block*50-5
    hi <- (block+1)*50+5
    neighbors <- neighbors[xy[neighbors,1]>=lo[1] & xy[neighbors,1]<hi[1] &
                           xy[neighbors,2]>=lo[2] & xy[neighbors,2]<hi[2]]
    context <- xyz[neighbors,,drop=FALSE]
    chosen <- select(context,center,8192L-nrow(reps))
    input <- rbind(reps,context[chosen,,drop=FALSE])
    input <- sweep(input,2,colMeans(input))
    if(nrow(input)<256L) input <- input[c(seq_len(nrow(input)),rep(1L,256L-nrow(input))),,drop=FALSE]
    prediction <- predict_pointnext(model,input,input,probabilities=FALSE)
    index <- .Call("pn_forest_knn_index",reps,PACKAGE="cloudweaverR")
    nearest <- .Call("pn_forest_knn_query_xyz",index,core,1L,PACKAGE="cloudweaverR")
    labels[rows] <- prediction$label[nearest]
    confidence[rows] <- prediction$confidence[nearest]
  }
  stopifnot(all(labels %in% model$config$classes),all(is.finite(confidence)))
  las <- lidR::add_lasattribute_manual(las,labels,"pred_label","CloudWeaver semantic class","uchar")
  las <- lidR::add_lasattribute_manual(las,confidence,"pred_conf","Winning-class probability","float")
  if (!is.null(output)) {
    dir.create(dirname(output),recursive=TRUE,showWarnings=FALSE)
    tmp <- tempfile(tmpdir=dirname(output),fileext=paste0(".",tools::file_ext(output)))
    on.exit(unlink(tmp),add=TRUE)
    .cloudweaver_write_las(las,tmp,public=FALSE)
    if (!file.rename(tmp,output)) stop("Buffered LAS export failed")
  }
  las
}
