# Fixed global grid, actual-point representatives, and exact original-row mapping.
.cloudweaver_voxel_contract <- function(model) {
 v<-model$config$voxel_contract
 if(is.null(v))return(NULL)
 required<-c('version','size','origin','features','representative','ties')
 if(!is.list(v)||!all(required%in%names(v))||!identical(v$version,1L)||length(v$size)!=1L||!is.finite(v$size)||v$size<=0||!v$features%in%c('full','voxel'))stop('Unsupported checkpoint voxel contract')
 legacy<-identical(v$origin,'source_min_xy_hag')&&identical(v$features,'voxel')&&identical(v$representative,'first_source_row')&&identical(v$ties,'lowest_source_index')
 global<-is.numeric(v$origin)&&length(v$origin)==3L&&all(is.finite(v$origin))&&identical(v$representative,'nearest_center')&&identical(v$ties,'first_original_row')
 if(!legacy&&!global)stop('Unsupported checkpoint voxel contract')
 v
}
.cloudweaver_forest_voxel_contract <- function(value) {
 !is.null(value)&&identical(value$origin,'source_min_xy_hag')&&identical(value$features,'voxel')&&identical(value$representative,'first_source_row')&&identical(value$ties,'lowest_source_index')
}
cloudweaver_voxel_sample <- function(xyz,voxel_size=.14,origin=c(0,0,0)) {
 xyz<-as.matrix(xyz)
 if(!is.numeric(xyz)||ncol(xyz)!=3L||nrow(xyz)<1L)stop('xyz must be a nonempty numeric N x 3 matrix')
 if(length(voxel_size)!=1L||!is.finite(voxel_size)||voxel_size<=0)stop('voxel_size must be one finite positive number')
 if(!is.numeric(origin)||length(origin)!=3L||any(!is.finite(origin)))stop('origin must contain three finite coordinates')
 storage.mode(xyz)<-'double'
 result<-.Call('pn_voxel_sample',xyz,as.double(voxel_size),as.double(origin),PACKAGE='cloudweaveR')
 result$voxel_size<-voxel_size;result$origin<-origin;result
}

cloudweaver_segment <- function(las,model,output=NULL,work_dir=tempfile('cloudweaveR-'),spatial_votes=3L,threads=8L,max_points=2e7,read_points=32768L,memory_budget_mb=256,batch_size=2L,voxel_size=NULL,voxel_origin=c(0,0,0),voxel_features=c('full','voxel'),spatial_engine=c('batched','reference'),reference_batch_size=2L,ground_method=c('ptd','csf'),cache_prepared=FALSE,ivf=FALSE) {
 ivf<-.cloudweaver_ivf_flag(ivf)
 if(ivf&&!.cloudweaver_forest_voxel_contract(model$config$voxel_contract))stop('ivf=TRUE is supported only for the released forest voxel workflow')
 if(.cloudweaver_uses_wui_blocks(model$config)) {
  if(!is.null(voxel_size))stop('Buffered WUI inference uses its saved 15 cm sampling grid')
  return(.cloudweaver_segment_wui_blocks(las,model,output,threads,max_points))
 }
 if(identical(model$config$point_sampling,'full_resolution')&&!is.null(voxel_size))stop('This checkpoint requires full-resolution points; voxel decimation is incompatible')
 saved<-.cloudweaver_voxel_contract(model)
 if(.cloudweaver_forest_voxel_contract(saved)) {
  if(!is.null(voxel_size))stop('cloudweaveR checkpoints use their saved source-minimum X/Y/HAG voxel grid')
  if(missing(batch_size))batch_size<-16L
  return(.cloudweaver_segment_forest(las,model,output,work_dir,spatial_votes,threads,max_points,read_points,memory_budget_mb,batch_size,saved,match.arg(ground_method),cache_prepared,ivf))
 }
 if(!is.null(saved)) {
  if(is.null(voxel_size))voxel_size<-saved$size
  if(missing(voxel_origin))voxel_origin<-saved$origin
  if(missing(voxel_features))voxel_features<-saved$features
  if(!identical(as.double(voxel_size),as.double(saved$size))||!identical(as.double(voxel_origin),as.double(saved$origin))||!identical(voxel_features,saved$features))stop('Prediction voxel grid/features differ from the trained checkpoint contract')
 }
 args<-list(las=las,model=model,output=output,work_dir=work_dir,spatial_votes=spatial_votes,threads=threads,max_points=max_points,read_points=read_points,memory_budget_mb=memory_budget_mb,batch_size=batch_size,spatial_engine=spatial_engine,reference_batch_size=reference_batch_size)
 if(is.null(voxel_size))return(do.call(.cloudweaver_segment_impl,args))
 .cloudweaver_require_las(las);schema<-.cloudweaver_model_schema(model);mode<-match.arg(voxel_features)
 extra<-c('pred_label','pred_conf','pred_direct','pred_rep_id')
 if(any(extra%in%names(las@data)))stop('Remove existing pred_label, pred_conf, pred_direct and pred_rep_id before voxel segmentation')
 if(nrow(las@data)>max_points)stop('LAS exceeds preprocessing max_points; partition it spatially')
 if(!is.null(output)&&(file.exists(output)||!grepl('[.]la[sz]$',output,ignore.case=TRUE)))stop('Output must be a new .las or .laz file')
 # Validate grid arguments before creating restart state.
 cloudweaver_voxel_sample(matrix(c(0,0,0),1),voxel_size,voxel_origin)
 config<-list(version=2L,source=.cloudweaver_las_signature(las),model=.model_signature(model),size=voxel_size,origin=voxel_origin,features=mode,preprocessing=schema$preprocessing,lidR=as.character(utils::packageVersion('lidR')),rlas=as.character(utils::packageVersion('rlas')))
 dir.create(work_dir,recursive=TRUE,showWarnings=FALSE);config_path<-file.path(work_dir,'voxel-config.rds')
 if(file.exists(config_path)){if(!identical(readRDS(config_path),config))stop('Voxel work directory contains a different source, model, grid or feature mode')}else {
  if(length(list.files(work_dir)))stop('New voxel work directory must be empty')
  .atomic_rds(config,config_path)
 }
 mapping<-cloudweaver_voxel_sample(as.matrix(las@data[,c('X','Y','Z'),with=FALSE]),voxel_size,voxel_origin)
 ids<-mapping$representative
 if(length(ids)<256L)stop('Voxel sampling retained fewer than 256 points; reduce voxel_size or use a larger cloud')
 representative<-las[ids,]
 args$las<-representative;args$output<-NULL;args$work_dir<-file.path(work_dir,'representatives')
 args$feature_id<-config
 if(mode=='full')args$feature_builder<-function() {
  full<-cloudweaver_features(las,model,threads=threads,max_points=max_points)
  .atomic_rds(as.numeric(full$hag),file.path(work_dir,'full-hag.rds'))
  full[ids,]
 }
 segmented<-do.call(.cloudweaver_segment_impl,args)
 # Read only one confidence per representative, never a whole-cloud class matrix.
 report<-readRDS(file.path(args$work_dir,'las-complete.rds'))$prediction
 confidence<-numeric(length(ids));con<-file(report$output,'rt');on.exit(close(con),add=TRUE)
 header<-readLines(con,1);count<-0L
 repeat {
  lines<-readLines(con,read_points);if(!length(lines))break
  d<-utils::read.csv(text=paste(c(header,lines),collapse='\n'),colClasses='character')
  index<-as.numeric(d$point_id);p<-as.numeric(d$confidence)
  if(anyNA(index)||any(index!=count+seq_len(nrow(d)))||length(p)!=nrow(d)||any(!is.finite(p)|p<0|p>1))stop('Invalid representative confidence or row IDs')
  confidence[index]<-p;count<-count+nrow(d)
 }
 if(count!=length(ids))stop('Incomplete representative predictions')
 result<-las;result@data<-data.table::copy(las@data)
 height<-if(mode=='full')readRDS(file.path(work_dir,'full-hag.rds')) else
   las$Z-segmented$Z[mapping$map]+segmented$hag[mapping$map]
 if(length(height)!=nrow(result@data)||any(!is.finite(height)))stop('Voxel HAG is incomplete')
 if('hag'%in%names(result@data))result<-lidR::remove_lasattribute(result,'hag')
 result<-lidR::add_lasattribute_manual(result,height,'hag','Height above ground, meters','float')
 result<-lidR::add_lasattribute_manual(result,as.integer(segmented$pred_label[mapping$map]),'pred_label','cloudweaveR semantic class code','uchar')
 result<-lidR::add_lasattribute_manual(result,confidence[mapping$map],'pred_conf','Representative class confidence','float')
 direct<-integer(nrow(las@data));direct[ids]<-1L
 result<-lidR::add_lasattribute_manual(result,direct,'pred_direct','1 direct; 0 inherited in voxel','uchar')
 result<-lidR::add_lasattribute_manual(result,as.double(ids[mapping$map]),'pred_rep_id','Representative original row ID','double')
 result@data<-data.table::as.data.table(.Call('pn_las_materialize',result@data,PACKAGE='cloudweaveR'))
 if(!is.null(output)) {
  dir.create(dirname(output),recursive=TRUE,showWarnings=FALSE)
  temporary<-tempfile('cloudweaveR-',tmpdir=dirname(output),fileext=if(grepl('[.]laz$',output,ignore.case=TRUE))'.laz'else'.las')
  on.exit(unlink(temporary),add=TRUE);.cloudweaver_write_las(result,temporary,public=TRUE)
  if(!file.rename(temporary,output))stop('Segmented voxel output commit failed')
 }
 .atomic_rds(list(config=config,points=nrow(las@data),representatives=length(ids),propagated=nrow(las@data)-length(ids),coverage=1,max_distance=mapping$max_distance,representative_rows=ids,prediction=report,output=output),file.path(work_dir,'voxel-complete.rds'))
 result
}

.cloudweaver_segment_forest <- function(las,model,output,work_dir,spatial_votes,threads,max_points,read_points,memory_budget_mb,batch_size,contract,ground_method,cache_prepared,ivf=FALSE) {
 ivf<-.cloudweaver_ivf_flag(ivf)
 if(!is.logical(cache_prepared)||length(cache_prepared)!=1L||is.na(cache_prepared))stop('cache_prepared must be TRUE or FALSE')
 .cloudweaver_require_las(las);schema<-.cloudweaver_model_schema(model)
 expected<-.cloudweaver_forest_preprocessing();cfg<-schema$preprocessing
 if(!identical(cfg$ground_method,'csf')||!identical(cfg$hag_method,'tin')||
    !identical(cfg$ground_args,expected$csf)||!identical(cfg$clamp_hag,TRUE)||
    cfg$tin_resolution!=expected$tin_resolution||cfg$below_ground_tolerance!=expected$below_ground_tolerance||
    !identical(cfg$isolated_voxel,list(resolution=.01,max_neighbors=1L)))stop('Checkpoint differs from the supported cloudweaveR raw preprocessing contract')
 if(any(c('pred_label','pred_conf','pred_confidence','foliage_prob','pred_direct','pred_rep_id')%in%names(las@data)))stop('Remove existing prediction attributes before cloudweaveR segmentation')
 if(nrow(las@data)>max_points)stop('LAS exceeds preprocessing max_points; partition it spatially')
 if(!is.null(output)&&(file.exists(output)||!grepl('[.]la[sz]$',output,ignore.case=TRUE)))stop('Output must be a new .las or .laz file')
 inference<-model$config$inference_contract
 if(is.null(inference))inference<-list(version=1L,mode='cloudweaver_knn_3d',grid_step=2,point_budget=as.integer(model$config$crop_point_budget),probabilities='mean_all_votes')
 inference<-.cloudweaver_forest_inference(inference)
 if(!identical(inference$version,1L)||!identical(inference$mode,'cloudweaver_knn_3d')||!is.finite(inference$grid_step)||inference$grid_step<=0||!identical(as.integer(inference$point_budget),as.integer(model$config$crop_point_budget))||!identical(inference$probabilities,'mean_all_votes'))stop('Unsupported cloudweaveR inference contract')
 dir.create(work_dir,recursive=TRUE,showWarnings=FALSE)
 config<-list(version=4L,source=.cloudweaver_las_signature(las),model=.model_signature(model),contract=contract,inference=inference,preprocessing=.cloudweaver_forest_preprocessing(),lidR=as.character(utils::packageVersion('lidR')),rlas=as.character(utils::packageVersion('rlas')))
 config$ground_method<-ground_method
 config$ivf<-ivf
 if(ground_method=='csf')config$RCSF<-as.character(utils::packageVersion('RCSF'))
 config_path<-.cloudweaver_forest_work_path(work_dir,'voxel-config.rds')
 if(file.exists(config_path)){if(!identical(.cloudweaver_forest_work_config(readRDS(config_path)),config))stop('cloudweaveR voxel work directory contains a different source, model or preprocessing stack')}else {
  if(length(list.files(work_dir)))stop('New cloudweaveR voxel work directory must be empty')
  .atomic_rds(config,config_path)
 }
 full_path<-file.path(work_dir,'full-features.rds')
 if(file.exists(full_path)) {
  prepared<-readRDS(full_path)
  preparation<-readRDS(file.path(work_dir,'preprocessing.rds'))
  if(lidR::is.empty(prepared)||nrow(prepared@data)!=preparation$points)stop('Cached native preparation is incomplete')
 } else {
  prepared<-.cloudweaver_preprocess_raw_forest(las,threads=threads,ground_method=ground_method,ivf=ivf)
  preparation<-attr(prepared,'cloudweaver_preprocessing')
  .atomic_rds(preparation,file.path(work_dir,'preprocessing.rds'))
  if(cache_prepared){
   temporary<-file.path(work_dir,'full-features.tmp.rds');saveRDS(prepared,temporary,compress=FALSE)
   if(!file.rename(temporary,full_path))stop('Full feature RDS commit failed')
  }
 }
 mapping<-.Call('pn_cloudweaver_voxel_sample',prepared@data$X,prepared@data$Y,prepared@data$hag,as.double(contract$size),PACKAGE='cloudweaveR')
 ids<-mapping$representative
 if(length(ids)<256L)stop('cloudweaveR voxel sampling retained fewer than 256 points')
 representatives<-prepared[ids,]
 g<-schema$geometry
 coordinates<-cbind(representatives@data$X,representatives@data$Y,representatives@data$hag)
 coordinates<-sweep(coordinates,2,mapping$origin,'-')
 coordinates[]<-.Call('pn_float32',as.numeric(coordinates),PACKAGE='cloudweaveR')
 geometry<-cloudweaver_forest_geometry(coordinates,radius=g$radius,min_neighbors=g$min_neighbors,max_neighbors=g$max_neighbors,threads=threads)
 for(name in intersect(c('Verticality','Linearity','Planarity','Sphericity','Anisotropy','Nx','Ny','Nz'),schema$names))representatives@data[[name]]<-as.numeric(geometry[,name])
 representatives@data[['GeometryValid']]<-as.integer(geometry[,'GeometryValid'])
 representatives@data[['NeighborCount']]<-as.integer(geometry[,'NeighborCount'])
 prediction_path<-.cloudweaver_forest_work_path(work_dir,'knn-prediction.rds')
 if(file.exists(prediction_path)) {
  segmented<-readRDS(prediction_path)
  if(length(segmented$label)!=length(ids)||length(segmented$confidence)!=length(ids)||length(segmented$foliage_probability)!=length(ids))stop('Cached cloudweaveR KNN prediction is incomplete')
 } else {
  segmented<-.predict_forest_knn(model,representatives,point_budget=as.integer(inference$point_budget),grid_step=inference$grid_step,batch_size=batch_size,coordinates=coordinates)
  .atomic_rds(segmented,prediction_path)
 }
 result<-prepared;result@data<-data.table::copy(prepared@data)
 result<-lidR::add_lasattribute_manual(result,as.integer(segmented$label[mapping$map]),'pred_label','cloudweaveR semantic class code','uchar')
 result<-lidR::add_lasattribute_manual(result,as.numeric(segmented$foliage_probability[mapping$map]),'foliage_prob','Class-4 foliage probability','float')
 result<-lidR::add_lasattribute_manual(result,as.numeric(segmented$confidence[mapping$map]),'pred_conf','Winning-class probability','float')
 direct<-integer(nrow(prepared@data));direct[ids]<-1L
 result<-lidR::add_lasattribute_manual(result,direct,'pred_direct','1 direct; 0 inherited in voxel','uchar')
 result<-lidR::add_lasattribute_manual(result,as.double(ids[mapping$map]),'pred_rep_id','Representative original row ID','double')
 result@data<-data.table::as.data.table(.Call('pn_las_materialize',result@data,PACKAGE='cloudweaveR'))
 if(!is.null(output)) {
  dir.create(dirname(output),recursive=TRUE,showWarnings=FALSE)
  temporary<-tempfile('cloudweaveR-',tmpdir=dirname(output),fileext=if(grepl('[.]laz$',output,ignore.case=TRUE))'.laz'else'.las')
  on.exit(unlink(temporary),add=TRUE);.cloudweaver_write_las(result,temporary,public=TRUE)
  if(!file.rename(temporary,output))stop('Segmented cloudweaveR output commit failed')
 }
 .atomic_rds(list(config=config,preparation=preparation,points=nrow(prepared@data),representatives=length(ids),propagated=nrow(prepared@data)-length(ids),coverage=1,max_distance=mapping$max_distance,origin=mapping$origin,dims=mapping$dims,representative_rows=ids,prediction=segmented[c('crops','grid_centers','minimum_votes','mean_votes','maximum_votes')],output=output),.cloudweaver_forest_work_path(work_dir,'voxel-complete.rds'))
 result
}
