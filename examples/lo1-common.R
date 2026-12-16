# Run examples from the repository root. This file defines helpers; it runs no model.
if(file.exists(file.path('R','startup.R')))local({
  runtime<-new.env(parent=baseenv())
  sys.source(file.path('R','startup.R'),envir=runtime)
  runtime$.cloudweaver_configure_runtime()
})
lo1_inputs <- function(root='.') {
  folder <- normalizePath(file.path(root,'examples'),winslash='/',mustWork=TRUE)
  manifest <- utils::read.csv(file.path(folder,'LO-1-manifest.csv'),stringsAsFactors=FALSE)
  expected <- c('LO-1-scans.zip','LO-1-C - Cloud.laz','LO-1-1 - Cloud.laz',
                'LO-1-2 - Cloud.laz','LO-1-3 - Cloud.laz')
  if(!identical(manifest$file,expected))stop('Unexpected LO-1 manifest')
  check <- function(name) {
    record <- manifest[manifest$file==name,]
    path <- file.path(folder,name)
    if(!file.exists(path)||file.size(path)!=record$bytes||
       !identical(digest::digest(file=path,algo='sha256'),record$sha256))
      stop('LO-1 checksum/size mismatch: ',path,'. Existing files are never overwritten.')
  }
  archive <- file.path(folder,expected[1]);check(expected[1])
  entries <- utils::unzip(archive,list=TRUE)$Name
  if(!setequal(entries,expected[-1])||length(entries)!=4L)stop('Unexpected LO-1 archive contents')
  for(name in expected[-1]) {
    if(!file.exists(file.path(folder,name)))utils::unzip(archive,files=name,exdir=folder)
    check(name)
  }
  stats::setNames(file.path(folder,expected[-1]),c('C','1','2','3'))
}

lo1_require <- function() {
  if(!'cloudweaveR'%in%loadedNamespaces()) {
    installation<-Sys.getenv('CLOUDWEAVER_HOME',file.path(Sys.getenv('LOCALAPPDATA'),'cloudweaveR','0.3.9'))
    activation<-file.path(installation,'activate.R')
    if(file.exists(activation))sys.source(activation,envir=.GlobalEnv)
  }
  if(!requireNamespace('cloudweaveR',quietly=TRUE)||utils::packageVersion('cloudweaveR')<'0.3.9')
    stop('Activate/install cloudweaveR 0.3.9 first. See docs/install-windows.md.')
  if(!requireNamespace('lidR',quietly=TRUE))stop('Install lidR')
}

lo1_forest_model <- function(root='.') {
  explicit <- Sys.getenv('CLOUDWEAVER_FOREST_MODEL')
  if(nzchar(explicit)) {
    if(!file.exists(explicit)||dir.exists(explicit))
      stop('CLOUDWEAVER_FOREST_MODEL does not identify a checkpoint file: ',explicit)
    return(normalizePath(explicit,winslash='/',mustWork=TRUE))
  }
  home <- Sys.getenv('CLOUDWEAVER_HOME')
  candidates <- c(if(nzchar(home))file.path(home,'models','forest_tls_mls','best.pt'),
                  file.path(root,'models','forest_tls_mls','best.pt'))
  found <- candidates[file.exists(candidates)&!dir.exists(candidates)]
  if(length(found))return(normalizePath(found[1],winslash='/',mustWork=TRUE))
  stop('Forest checkpoint not found. Source installation does not include weights. ',
       'Pass model="C:/path/to/forest_tls_mls/best.pt", set ',
       'Sys.setenv(CLOUDWEAVER_FOREST_MODEL="C:/path/to/best.pt"), or activate ',
       'a release containing the forest model. See examples/README.md.')
}

lo1_new_output <- function(path) {
  if(dir.exists(path)&&length(list.files(path,all.files=TRUE,no..=TRUE)))
    stop('Choose a new/empty example output directory: ',path)
  dir.create(path,recursive=TRUE,showWarnings=FALSE)
  path
}

lo1_reference_bounds <- function(inputs=lo1_inputs(),width=40) {
  if(length(width)!=1L||!is.finite(width)||width<=0)stop('width must be positive meters')
  sample<-lidR::readLAS(inputs[['C']],select='xyz',filter='-keep_every_nth 1000')
  if(lidR::is.empty(sample))stop('Reference sample is empty')
  # Data-derived demo center, not a surveyed plot center.
  center<-c(stats::median(sample$X),stats::median(sample$Y))
  stats::setNames(c(center-width/2,center+width/2),c('xmin','ymin','xmax','ymax'))
}

lo1_crop_inputs <- function(inputs,bounds=NULL,output_dir) {
  if(is.null(bounds))return(inputs)
  if(!is.numeric(bounds)||length(bounds)!=4L||any(!is.finite(bounds))||
     bounds[1]>=bounds[3]||bounds[2]>=bounds[4])stop('bounds must be xmin,ymin,xmax,ymax')
  lo1_new_output(output_dir);result<-inputs;counts<-numeric(length(inputs))
  filter<-sprintf('-keep_xy %.12f %.12f %.12f %.12f',bounds[1],bounds[2],bounds[3],bounds[4])
  for(i in seq_along(inputs)) {
    las<-lidR::readLAS(inputs[[i]],filter=filter)
    if(lidR::is.empty(las)||nrow(las@data)<256L)stop('Common window has fewer than 256 points in scan ',names(inputs)[i])
    counts[i]<-nrow(las@data)
    result[[i]]<-file.path(output_dir,paste0('station-',names(inputs)[i],'.laz'))
    cloudweaveR:::.cloudweaver_write_las(las,result[[i]],public=FALSE)
  }
  saveRDS(list(bounds=bounds,inputs=inputs,points=stats::setNames(counts,names(inputs))),
    file.path(output_dir,'window.rds'))
  result
}

lo1_transform <- function(report) {
  doc <- jsonlite::read_json(report,simplifyVector=FALSE)
  T <- do.call(rbind,lapply(doc$scans[[2]]$transform,unlist))
  if(!identical(dim(T),c(4L,4L))||any(!is.finite(T))||
     max(abs(T[4,]-c(0,0,0,1)))>1e-8||
     max(abs(t(T[1:3,1:3])%*%T[1:3,1:3]-diag(3)))>1e-5||
     abs(det(T[1:3,1:3])-1)>1e-5)stop('Invalid rigid registration transform')
  list(matrix=T,overlap=doc$diagnostics$held_out$overlap,
       rmse_m=doc$diagnostics$held_out$rmse)
}

# Assemble each original/preclassified scan exactly once. Pair outputs already
# include the reference and must not be concatenated to build this four-scan cloud.
lo1_merge_registered <- function(inputs,transforms,output) {
  if(file.exists(output))stop('Output already exists: ',output)
  clouds <- vector('list',length(inputs));counts <- numeric(length(inputs))
  for(i in seq_along(inputs)) {
    las <- lidR::readLAS(inputs[[i]])
    if(lidR::is.empty(las))stop('Empty LO-1 scan')
    counts[i] <- nrow(las@data)
    T <- transforms[[names(inputs)[i]]]
    xyz <- as.matrix(las@data[,c('X','Y','Z'),with=FALSE])
    moved <- sweep(xyz%*%t(T[1:3,1:3]),2,T[1:3,4],'+')
    for(j in 1:3)las@data[[c('X','Y','Z')[j]]] <- moved[,j]
    if('registration_scan'%in%names(las@data))stop('registration_scan already exists')
    las <- lidR::add_lasattribute_manual(las,rep.int(as.integer(i-1L),nrow(las@data)),
      'registration_scan','0=C, 1=station 1, 2=station 2, 3=station 3','uchar')
    # Reconstructing LAS refreshes spatial header bounds after XYZ transformation.
    clouds[[i]] <- lidR::LAS(las@data,header=las@header,crs=sf::st_crs(las),check=FALSE)
  }
  merged <- do.call(rbind,clouds)
  stopifnot(nrow(merged@data)==sum(counts))
  staged <- tempfile('lo1-',tmpdir=dirname(output),fileext='.laz')
  on.exit(unlink(staged),add=TRUE)
  # Package writer materializes compact R columns before stock rlas serialization.
  # This version-pinned example deliberately retains all shared extras.
  cloudweaveR:::.cloudweaver_write_las(merged,staged,public=FALSE)
  if(rlas::read.lasheader(staged)[['Number of point records']]!=sum(counts))stop('Merged count mismatch')
  if(!file.rename(staged,output))stop('Could not commit merged LO-1 output')
  list(output=output,points=sum(counts),per_scan=stats::setNames(counts,names(inputs)))
}

lo1_register_pairs <- function(inputs,output_dir,semantic=FALSE) {
  transforms <- list(C=diag(4));rows <- list()
  for(id in c('1','2','3')) {
    output <- file.path(output_dir,paste0('station-',id,'-to-C.laz'))
    if(semantic) {
      fit <- cloudweaveR::register_tls_scans_semantic(inputs[['C']],inputs[[id]],output=output)
    } else {
      fit <- cloudweaveR::register_tls_scans(inputs[['C']],inputs[[id]],output=output,
        max_distance=2,voxel_size=.2,min_overlap=.1)
    }
    pose <- lo1_transform(fit$report);transforms[[id]] <- pose$matrix
    rows[[id]] <- data.frame(station=id,reference='C',pair_output=fit$output,
      report=fit$report,held_out_overlap=pose$overlap,held_out_rmse_m=pose$rmse_m)
  }
  summary <- do.call(rbind,rows)
  utils::write.csv(summary,file.path(output_dir,'pair-quality.csv'),row.names=FALSE)
  saveRDS(transforms,file.path(output_dir,'transforms.rds'))
  merged <- lo1_merge_registered(inputs,transforms,file.path(output_dir,'LO-1_registered.laz'))
  saveRDS(list(semantic=semantic,inputs=inputs,transforms=transforms,summary=summary,
              merged=merged,package=as.character(utils::packageVersion('cloudweaveR'))),
          file.path(output_dir,'complete.rds'))
  list(pairs=summary,merged=merged)
}
