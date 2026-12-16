.cloudweaver_require_las <- function(las) {
 for(package in c('lidR','rlas','data.table'))if(!requireNamespace(package,quietly=TRUE))stop('Install ',package,' for the LAS interface')
 if(!methods::is(las,'LAS'))stop('las must be a lidR LAS object read with lidR::readLAS()')
 d<-las@data
 if(!all(c('X','Y','Z','Intensity')%in%names(d)))stop('Standard LAS X, Y, Z and Intensity fields are required')
 if(nrow(d)<256)stop('At least 256 points are required for this PointNeXt-S interface')
 for(name in c('X','Y','Z','Intensity'))if(any(!is.finite(d[[name]])))stop('Nonfinite ',name,' values are unsupported')
 if(any(d$Intensity<0|d$Intensity>65535|d$Intensity!=floor(d$Intensity)))stop('Intensity must contain standard unsigned-short values 0..65535')
 if(requireNamespace('sf',quietly=TRUE)) {
  crs<-sf::st_crs(las)
  if(!is.na(crs)) {
   if(isTRUE(sf::st_is_longlat(crs)))stop('Reproject geographic coordinates to a metric projected CRS before segmentation')
   units<-crs$units_gdal
   if(!is.null(units)&&!is.na(units)&&!tolower(units)%in%c('metre','meter','metres','meters','m'))stop('LAS CRS units must be meters; reproject first')
  }
 }
 invisible(TRUE)
}
.cloudweaver_model_schema <- function(model) {
 .cloudweaver_voxel_contract(model)
 cfg<-model$config;schema<-cfg$feature_schema
 supported<-list(forest7=cloudweaver_forest_schema(preset='eigen7')$names,forest12=cloudweaver_forest_schema(preset='eigen12')$names,intensity8=pointnext_dales_schema(include_intensity=FALSE)$names,intensity9=pointnext_dales_schema(include_intensity=TRUE)$names,shape12=pointnext_shape_schema()$names,eigen13=cloudweaver_wui_schema('eigen13')$names,geometry12=cloudweaver_wui_schema('geometry12')$names)
 preset<-names(supported)[vapply(supported,identical,logical(1),schema$names)]
 if(length(preset)!=1L)stop('LAS interface received an unsupported predictor schema')
 if(preset%in%c('shape12','eigen13','geometry12')) {
  g<-schema$geometry
  if(!identical(g$method,'balanced_cube')||!identical(g$version,1L)||!identical(g$weighting,'inverse_cell_count_within_query'))stop('Unsupported balanced-cube geometry contract')
  invisible(pointnext_geometry_balanced(matrix(0,1,3),neighborhood=g$neighborhood,cell_size=g$cell_size,origin=g$origin,threads=1L))
 }else if(preset%in%c('forest7','forest12')) {
  g<-schema$geometry
  if(!identical(g$method,'metric_covariance')||!identical(g$version,1L)||!identical(g$deterministic_cap,'lowest_source_index')||!identical(g$covariance,'population'))stop('Unsupported forest metric-covariance geometry contract')
 }
 required<-if(preset%in%c('forest7','forest12'))c('version','family','ground_method','ground_args','hag_method','tin_resolution','below_ground_tolerance','clamp_hag') else c('version','ground_method','ground_args','k','hag_method','terrain_resolution','ground_grid','hag_k','hag_rmax')
 expected_version<-if(preset%in%c('forest7','forest12'))1L else 2L
 if(is.null(schema$preprocessing)||!all(required%in%names(schema$preprocessing))||!identical(as.integer(schema$preprocessing$version),expected_version))stop('Checkpoint does not contain the supported preprocessing contract')
 if(is.null(cfg$crop_contract)||is.null(cfg$crop_point_budget))stop('Checkpoint must contain the trained core/context geometry and point budget')
 .core_contract(cfg$crop_contract,cfg$crop_point_budget)
 if(!is.numeric(cfg$classes)||anyNA(cfg$classes)||any(cfg$classes!=floor(cfg$classes))||any(cfg$classes<0|cfg$classes>255))stop('LAS pred_label requires integer class codes in 0..255')
 schema
}
cloudweaver_backend_info <- function() {
 info<-pointnext_backend_info();info$package<-as.character(utils::packageVersion('cloudweaveR'));info$native_dll<-.cloudweaver_native_path()
 info$registration<-'not implemented';info
}
cloudweaver_load_model <- function(path,device='cuda',native_dll=NULL) {
 if(!file.exists(path))stop('Checkpoint not found: ',path)
 manifest_path<-file.path(dirname(path),'manifest.rds')
 if(file.exists(manifest_path)) {
  manifest<-readRDS(manifest_path)
  if(.cloudweaver_model_manifest_format(manifest$format)&&(!identical(basename(path),manifest$checkpoint)||!identical(digest::digest(file=path,algo='sha256'),manifest$sha256)))stop('Transferred model checksum/path mismatch')
 }
 if(is.null(native_dll))pointnext_native_load()else pointnext_native_load(native_dll)
 model<-load_pointnext(path,device=device)
 if(!.cloudweaver_uses_wui_blocks(model$config)).cloudweaver_model_schema(model)
 model
}
cloudweaver_features <- function(las,model,threads=8L,max_points=2e7) {
 .cloudweaver_require_las(las);schema<-.cloudweaver_model_schema(model);cfg<-schema$preprocessing
 for(package in intersect(names(schema$software),c('lidR','RCSF','RcppEigen'))) {
  if(!requireNamespace(package,quietly=TRUE)||as.character(utils::packageVersion(package))!=schema$software[[package]])stop('Checkpoint feature stack requires ',package,' ',schema$software[[package]],'; install the matching version before preprocessing')
 }
 if(nrow(las@data)>max_points)stop('LAS exceeds the one-object preprocessing limit; partition it spatially before processing')
 if(length(threads)!=1||!is.finite(threads)||threads<1)stop('threads must be positive')
 if(!cfg$ground_method%in%c('csf','ptd')||!cfg$hag_method%in%c('raster_tin','knnidw','tin'))stop('Unsupported saved terrain algorithm')
 # data.table needs an explicit copy: never change the caller's LAS by reference.
 las@data<-data.table::copy(las@data)
 for(name in intersect(c('hag','Anisotropy','Linearity','Planarity','Sphericity','Verticality','Nx','Ny','Nz','RawIntensity','IntensityNormalized','GeometryValid','NormalValid','GeomCells','NeighborCount'),names(las@data)))las<-lidR::remove_lasattribute(las,name)
 if('RawIntensity'%in%schema$names)las<-lidR::add_lasattribute_manual(las,as.integer(las@data$Intensity),'RawIntensity','Original standard LAS intensity','int')
 if('IntensityNormalized'%in%schema$names) {
  contract<-schema$intensity
  if(!inherits(contract,'cloudweaver_intensity_contract')||!contract$source%in%names(las@data))stop('The checkpoint intensity source is absent from this LAS: ',contract$source)
  normalized<-cloudweaver_standardize_intensity(las@data[[contract$source]],contract)
  clipped<-attr(normalized,'clipped');normalized<-as.numeric(normalized)
  if(clipped>0)message('Intensity translation clipped ',clipped,' point(s) using the saved ',contract$encoding,' calibration')
  las<-lidR::add_lasattribute_manual(las,normalized,'IntensityNormalized','Explicitly calibrated intensity on [0,1]','float')
 }
 las@data$Classification<-rep(1L,nrow(las@data))
 args<-if(cfg$ground_method=='csf')utils::modifyList(list(sloop_smooth=FALSE,class_threshold=.5,cloth_resolution=1,rigidness=2L,iterations=500L),cfg$ground_args)else cfg$ground_args
 algorithm<-do.call(if(cfg$ground_method=='csf')lidR::csf else lidR::ptd,args)
 old_threads<-lidR::get_lidr_threads();on.exit(lidR::set_lidr_threads(old_threads),add=TRUE);lidR::set_lidr_threads(threads)
 las<-lidR::classify_ground(las,algorithm,last_returns=FALSE)
 xyz<-as.matrix(las@data[,c('X','Y','Z'),with=FALSE]);ground<-las@data$Classification==2L
 if(sum(ground)<3)stop('Too few estimated ground points for HAG; inspect the cloud and saved ground parameters')
 if(cfg$hag_method=='raster_tin') {
  if(!requireNamespace('terra',quietly=TRUE))stop('terra required by this checkpoint terrain contract')
  ids<-.Call('pn_dales_ground_grid',xyz,ground,as.double(cfg$ground_grid),PACKAGE='cloudweaveR')
  crs<-sf::st_crs(las)
  terrain_points<-lidR::LAS(data.frame(X=xyz[ids,1],Y=xyz[ids,2],Z=xyz[ids,3],Classification=2L),crs=crs,check=FALSE)
  terrain_points[['Z scale factor']]<-las[['Z scale factor']]
  r<-cfg$terrain_resolution
  template<-terra::rast(xmin=floor(min(xyz[,1])/r)*r,xmax=(floor(max(xyz[,1])/r)+1)*r,ymin=floor(min(xyz[,2])/r)*r,ymax=(floor(max(xyz[,2])/r)+1)*r,resolution=r,crs=if(is.na(crs))''else crs$wkt)
  dtm<-lidR::rasterize_terrain(terrain_points,res=template,algorithm=lidR::tin(),use_class=2L,shape='bbox',pkg='terra')
  las<-lidR::height_above_ground(las,dtm)
 }else if(cfg$hag_method=='knnidw') {
  las<-lidR::height_above_ground(las,lidR::knnidw(k=cfg$hag_k,p=2,rmax=cfg$hag_rmax),use_class=2L)
 }else {
  las<-lidR::height_above_ground(las,lidR::tin(),use_class=2L)
  if(isTRUE(cfg$clamp_hag))las@data$hag<-pmax(0,las@data$hag)
 }
 if(any(!is.finite(las@data$hag)))stop('HAG contains missing values; the saved terrain method could not cover this cloud')
 if(identical(schema$geometry$method,'balanced_cube')) {
  g<-schema$geometry;geometry<-pointnext_geometry_balanced(xyz,neighborhood=g$neighborhood,cell_size=g$cell_size,origin=g$origin,threads=threads)
  for(name in c('Linearity','Planarity','Sphericity','Anisotropy','Nx','Ny','Nz'))las<-lidR::add_lasattribute_manual(las,geometry[,name],name,paste('Balanced cube',name),'float')
  if('Verticality'%in%schema$names) {
   verticality<-ifelse(geometry[,'NormalValid']==1,1-abs(geometry[,'Nz']),0)
   las<-lidR::add_lasattribute_manual(las,verticality,'Verticality','One minus absolute normal Z; zero when invalid','float')
  }
  for(name in c('GeometryValid','NormalValid'))las<-lidR::add_lasattribute_manual(las,as.integer(geometry[,name]),name,name,'uchar')
  las<-lidR::add_lasattribute_manual(las,as.integer(geometry[,'OccupiedCells']),'GeomCells','Occupied geometry cells','int')
 }else if(identical(schema$geometry$method,'metric_covariance')) {
  g<-schema$geometry
  geometry<-cloudweaver_forest_geometry(xyz,radius=g$radius,min_neighbors=g$min_neighbors,max_neighbors=g$max_neighbors,threads=threads)
  for(name in intersect(c('Verticality','Linearity','Planarity','Sphericity','Anisotropy','Nx','Ny','Nz'),schema$names))las<-lidR::add_lasattribute_manual(las,geometry[,name],name,paste('Metric covariance',name),'float')
  las<-lidR::add_lasattribute_manual(las,as.integer(geometry[,'GeometryValid']),'GeometryValid','Metric covariance validity','uchar')
  las<-lidR::add_lasattribute_manual(las,as.integer(geometry[,'NeighborCount']),'NeighborCount','Metric covariance neighbor count','int')
 }else {
  geometry<-pointnext_geometry(xyz,cfg$k,threads)
  for(name in c('Anisotropy','Nx','Ny','Nz'))las<-lidR::add_lasattribute_manual(las,geometry[,name],name,paste('kNN PCA',name),'float')
 }
 las
}
.cloudweaver_las_signature <- function(las,chunk=32768L) {
 hashes<-vapply(seq(1,nrow(las@data),by=chunk),function(start)digest::digest(as.data.frame(las@data[start:min(nrow(las@data),start+chunk-1),]),algo='sha256'),character(1))
 digest::digest(list(header=las@header,chunks=hashes),algo='sha256')
}
.cloudweaver_write_las <- function(las,path,public=FALSE) {
 # Do not let rlas collapse nonconstant R compact sequences to one value.
 las@data<-data.table::as.data.table(.Call('pn_las_materialize',las@data,PACKAGE='cloudweaveR'))
 if(public)las<-.cloudweaver_export_fields(las)
 lidR::writeLAS(las,path,index=FALSE)
}
.cloudweaver_segment_impl <- function(las,model,output=NULL,work_dir=tempfile('cloudweaveR-'),spatial_votes=3L,threads=8L,max_points=2e7,read_points=32768L,memory_budget_mb=256,batch_size=2L,feature_builder=NULL,feature_id=NULL,spatial_engine=c("batched","reference"),reference_batch_size=2L) {
 .cloudweaver_require_las(las);schema<-.cloudweaver_model_schema(model)
 if(any(c('pred_label','pred_conf','pred_confidence')%in%names(las@data)))stop('LAS already has prediction attributes; remove them explicitly before replacing predictions')
 if(!is.null(output)&&file.exists(output))stop('Output already exists: ',output)
 if(nrow(las@data)>max_points)stop('LAS exceeds preprocessing max_points; partition it spatially')
 dir.create(work_dir,recursive=TRUE,showWarnings=FALSE)
 config<-list(version=2L,source=.cloudweaver_las_signature(las),model=.model_signature(model),preprocessing=schema$preprocessing,geometry_runtime=.cloudweaver_geometry_runtime(schema),lidR=as.character(utils::packageVersion('lidR')),rlas=as.character(utils::packageVersion('rlas')))
 if(!is.null(feature_id))config$feature_source<-feature_id
 config_path<-file.path(work_dir,'las-config.rds')
 if(file.exists(config_path)){if(!identical(readRDS(config_path),config))stop('LAS work directory contains a different source, model or preprocessing stack')}else {
  if(length(list.files(work_dir)))stop('New LAS work directory must be empty')
  .atomic_rds(config,config_path)
 }
 feature_path<-file.path(work_dir,'features.las')
 hag_path<-file.path(work_dir,'feature-hag.rds')
 if(!file.exists(feature_path)) {
  features<-if(is.null(feature_builder))cloudweaver_features(las,model,threads=threads,max_points=max_points)else feature_builder()
  temporary<-file.path(work_dir,'features.tmp.las');.cloudweaver_write_las(features,temporary)
  if(length(features$hag)!=nrow(las@data)||any(!is.finite(features$hag)))stop('Feature HAG is incomplete')
  .atomic_rds(as.numeric(features$hag),hag_path)
  if(!file.rename(temporary,feature_path))stop('Feature LAS commit failed')
  rm(features);gc()
 }
 report<-predict_pointnext_las(model,feature_path,file.path(work_dir,'prediction'),point_budget=model$config$crop_point_budget,read_points=read_points,memory_budget_mb=memory_budget_mb,batch_size=batch_size,spatial_votes=spatial_votes,spatial_engine=spatial_engine,reference_batch_size=reference_batch_size)
 if(report$points!=nrow(las@data)||report$min_coverage!=spatial_votes)stop('Prediction coverage or source point count mismatch')
 labels<-integer(nrow(las@data));confidence<-numeric(nrow(las@data));con<-file(report$output,'rt');on.exit(close(con),add=TRUE);header<-readLines(con,1);count<-0
 repeat {
  lines<-readLines(con,read_points);if(!length(lines))break
  d<-utils::read.csv(text=paste(c(header,lines),collapse='\n'),colClasses='character')
  id<-as.numeric(d$point_id);label<-as.integer(d$label);conf<-as.numeric(d$confidence)
  if(anyNA(id)||any(id!=count+seq_len(nrow(d)))||anyNA(label)||any(!label%in%model$config$classes)||anyNA(conf)||any(conf<0|conf>1))stop('Predictions have invalid original row IDs, classes, or confidence')
  labels[count+seq_len(nrow(d))]<-label;confidence[count+seq_len(nrow(d))]<-conf;count<-count+nrow(d)
 }
 if(count!=length(labels))stop('Incomplete prediction CSV')
 result<-las;result@data<-data.table::copy(las@data)
 height<-readRDS(hag_path)
 if(length(height)!=nrow(result@data)||any(!is.finite(height)))stop('Cached feature HAG is incomplete')
 if('hag'%in%names(result@data))result<-lidR::remove_lasattribute(result,'hag')
 result<-lidR::add_lasattribute_manual(result,height,'hag','Height above ground, meters','float')
 result<-lidR::add_lasattribute_manual(result,labels,'pred_label','cloudweaveR semantic class code','uchar')
 result<-lidR::add_lasattribute_manual(result,confidence,'pred_conf','cloudweaveR winning-class probability','float')
 result@data<-data.table::as.data.table(.Call('pn_las_materialize',result@data,PACKAGE='cloudweaveR'))
 if(!is.null(output)) {
  if(!grepl('[.]la[sz]$',output,ignore.case=TRUE))stop('Output needs a .las or .laz extension')
  dir.create(dirname(output),recursive=TRUE,showWarnings=FALSE)
  temporary<-tempfile('cloudweaveR-',tmpdir=dirname(output),fileext=if(grepl('[.]laz$',output,ignore.case=TRUE))'.laz'else'.las')
  on.exit(unlink(temporary),add=TRUE);.cloudweaver_write_las(result,temporary,public=TRUE)
  if(!file.rename(temporary,output))stop('Segmented output commit failed')
 }
 .atomic_rds(list(source=config$source,model=config$model,classes=model$config$classes,prediction=report,output=output,points=count,preprocessing=schema$preprocessing),file.path(work_dir,'las-complete.rds'))
 result
}
cloudweaver_predict_file <- function(path,model,output=paste0(tools::file_path_sans_ext(path),'_segmented.laz'),...) {
 if(!requireNamespace('lidR',quietly=TRUE))stop('Install lidR for LAS file input')
 if(!file.exists(path))stop('LAS/LAZ file not found: ',path)
 if(!is.null(output)&&identical(normalizePath(path,winslash='/'),normalizePath(output,winslash='/',mustWork=FALSE)))stop('Output must differ from source')
 las<-.cw_read_cloud(path);cloudweaver_segment(las,model,output=output,...)
}
cloudweaver_bundle_model <- function(checkpoint,directory) {
 if(!file.exists(checkpoint))stop('Checkpoint not found')
 if(dir.exists(directory)&&length(list.files(directory,all.files=TRUE,no..=TRUE)))stop('Model bundle directory must be new or empty')
 dir.create(directory,recursive=TRUE,showWarnings=FALSE)
 target<-file.path(directory,'best.pt');if(!file.copy(checkpoint,target))stop('Checkpoint copy failed')
 state<-torch::torch_load(target,device='cpu')
 if(!identical(state$format,'pointnextR-v1'))stop('Unsupported checkpoint format; use native R training checkpoints')
 original_sha256<-digest::digest(file=checkpoint,algo='sha256')
 canonical<-.cloudweaver_canonical_config(state$config)
 if(!identical(canonical,state$config)) {
  state$config<-canonical
  torch::torch_save(state,target)
 }
 state$config$feature_schema<-.cloudweaver_restore_schema_classes(state$config$feature_schema)
 manifest<-list(source_sha256=original_sha256,format='cloudweaveR-model-v1',checkpoint='best.pt',sha256=digest::digest(file=target,algo='sha256'),config=state$config,epoch=state$epoch,cloudweaveR=as.character(utils::packageVersion('cloudweaveR')),torch=as.character(utils::packageVersion('torch')))
 saveRDS(manifest,file.path(directory,'manifest.rds'));manifest
}
