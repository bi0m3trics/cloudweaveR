# Full-resolution DALES: density-balanced cube geometry, 12 inputs, 10 epochs.
library(cloudweaverR);library(torch);library(lidR)
torch_set_num_threads(4);lidR::set_lidr_threads(8)
.s12_atomic<-getFromNamespace('.atomic_rds','cloudweaverR');.s12_write<-getFromNamespace('.cloudweaver_write_las','cloudweaverR')
.s12_arg<-function(name,default){a<-commandArgs(TRUE);x<-a[startsWith(a,paste0('--',name,'='))];if(length(x))substring(x[1],nchar(name)+4L)else default}
.s12_work<-normalizePath(Sys.getenv('POINTNEXT_DALES_WORK','dales-work'),winslash='/');.s12_run<-file.path(.s12_work,'shape12-balanced-10-v1');dir.create(.s12_run,recursive=TRUE,showWarnings=FALSE)
.s12_target<-'5175_54395_new';.s12_initial<-file.path(.s12_work,'intensity-100-v1/model/best.pt');.s12_sha<-digest::digest(file=.s12_initial,algo='sha256')
.s12_parent<-cloudweaver_load_model(.s12_initial,'cpu');.s12_schema<-cloudweaverR:::pointnext_shape_schema(neighborhood=1,cell_size=.2)
.s12_schema$preprocessing<-.s12_parent$config$feature_schema$preprocessing;.s12_schema$preprocessing$threads<-8L;.s12_schema$preprocessing$output_format<-'las';.s12_schema$preprocessing$geometry<-.s12_schema$geometry
.s12_software<-vapply(c('lidR','rlas','RCSF','RcppEigen'),function(p)as.character(packageVersion(p)),character(1));.s12_schema$software<-.s12_software
.s12_contract<-.s12_parent$config$crop_contract;.s12_contract$context_cell_size<-.2
.s12_model<-function(device='cpu') {
 model<-cloudweaverR:::pointnext_dales_s(radius=3,device='cpu',feature_schema=.s12_schema,crop_contract=.s12_contract);model$config$crop_point_budget<-4096L;model$config$point_sampling<-'full_resolution'
 model$config$density_augmentation<-list(kind='random_retention',keep=c(.35,1))
 model$config$adaptation<-list(kind='full-resolution-shape12',initial_sha256=.s12_sha,initial_epoch=81L,epochs=10L,new_stem_channels='zero initialized')
 state<-.s12_parent$state_dict();state[['stem.weight']]<-torch_cat(list(state[['stem.weight']],torch_zeros(c(32,3,1))),dim=2)
 model$load_state_dict(state);model$to(device=device);model$eval();model
}
.s12_base<-.s12_model();.s12_sources<-readRDS(file.path(.s12_work,'converted/manifest.rds'));.s12_sources<-.s12_sources[.s12_sources$split=='train'|.s12_sources$tile==.s12_target,]
.s12_protocol<-list(version=1L,epochs=10L,initial_checkpoint=.s12_initial,initial_sha256=.s12_sha,schema=.s12_schema,crop_contract=.s12_contract,density_augmentation=.s12_base$config$density_augmentation,sources=.s12_sources,seed=2026L,lr=.001,min_lr=1e-5,batch_size=2L,banks=3L,crops_per_tile=32L,validation_crops_per_tile=64L,label_smoothing=.2,loss='ce',selection_metric='IoU',point_sampling='full_resolution')
protocol_path<-file.path(.s12_run,'protocol.rds');if(file.exists(protocol_path))stopifnot(identical(readRDS(protocol_path),.s12_protocol))else .s12_atomic(.s12_protocol,protocol_path)
.s12_features_dir<-file.path(.s12_run,'features');dir.create(.s12_features_dir,showWarnings=FALSE)
software_path<-file.path(.s12_features_dir,'software.rds');if(file.exists(software_path))stopifnot(identical(readRDS(software_path),.s12_software))else .s12_atomic(.s12_software,software_path)
.s12_features<-function(part=1L,parts=1L) {
 for(i in which((seq_len(nrow(.s12_sources))-1L)%%parts==part-1L)) {
  row<-.s12_sources[i,];folder<-file.path(.s12_features_dir,row$split);dir.create(folder,recursive=TRUE,showWarnings=FALSE);path<-file.path(folder,paste0(row$tile,'.las'));marker<-paste0(path,'.rds')
  source_sha<-digest::digest(file=row$path,algo='sha256');stamp<-list(config=.s12_schema$preprocessing,source=source_sha,software=.s12_software)
  if(file.exists(marker)&&file.exists(path)){stopifnot(identical(readRDS(marker)$stamp,stamp));message('shape features cached ',row$tile);next}
  start<-proc.time()[['elapsed']];message('SHAPE12 FEATURE START ',i,'/30 ',row$tile,' ',Sys.time())
  las<-readLAS(row$path);stopifnot(nrow(las@data)==row$points,all(las$PointID==seq_len(row$points)))
  features<-cloudweaverR:::cloudweaver_features(las,.s12_base,threads=8L);rm(las);gc()
  stopifnot(nrow(features@data)==row$points,all(features$PointID==seq_len(row$points)),all(features$RawIntensity==features$Intensity))
  qa<-list(geometry_valid=mean(features$GeometryValid),normal_valid=mean(features$NormalValid),occupied_cells=quantile(features$GeomCells,c(0,.01,.5,.99,1)),max_identity_error=max(abs(features$Anisotropy-features$Linearity-features$Planarity)),points=row$points)
  temporary<-paste0(path,'.tmp.las');.s12_write(features,temporary);if(file.exists(path))unlink(path);if(!file.rename(temporary,path))stop('Shape feature commit failed')
  info<-list(stamp=stamp,output=normalizePath(path,winslash='/'),points=row$points,qa=qa,timing=list(total=proc.time()[['elapsed']]-start),sha256=digest::digest(file=path,algo='sha256'));.s12_atomic(info,marker);rm(features);gc()
  message('SHAPE12 FEATURE COMPLETE ',row$tile,' ',round(info$timing$total,1),' s ',Sys.time())
 }
}
.s12_train_predict<-function() {
 manifest<-do.call(rbind,lapply(seq_len(nrow(.s12_sources)),function(i){r<-.s12_sources[i,];p<-file.path(.s12_features_dir,r$split,paste0(r$tile,'.las'));m<-readRDS(paste0(p,'.rds'));stopifnot(m$points==r$points);data.frame(split=r$split,tile=r$tile,points=m$points,path=p)}))
 .s12_atomic(manifest,file.path(.s12_features_dir,'manifest.rds'));write.csv(manifest,file.path(.s12_features_dir,'manifest.csv'),row.names=FALSE)
 prepared<-cloudweaverR:::pointnext_prepare_dales_experiment(.s12_features_dir,file.path(.s12_run,'crops'),banks=3L,crops_per_tile=32L,validation_crops_per_tile=64L,seed=2026L,feature_schema=.s12_schema,context_cell_size=.2)
 previous<-readRDS(file.path(.s12_work,'intensity-100-v1/crops/datasets.rds'));stopifnot(identical(sort(unique(previous$datasets$train$sites)),sort(unique(prepared$datasets$train$sites))),identical(sort(unique(previous$datasets$validation$sites)),sort(unique(prepared$datasets$validation$sites))));rm(previous);gc()
 model<-.s12_model('cuda');stopifnot(identical(prepared$config$schema,model$config$feature_schema),identical(prepared$contract,model$config$crop_contract))
 initial_path<-file.path(.s12_run,'initial-validation.rds');if(!file.exists(initial_path)){m<-evaluate_pointnext(model,prepared$datasets$validation);.s12_atomic(m,initial_path);message('INITIAL SHAPE12 VALIDATION F1 ',m$macro['F1'],' IoU ',m$macro['IoU'])}
 directory<-file.path(.s12_run,'model');latest<-file.path(directory,'latest.pt');completed<-0L;if(file.exists(latest)){s<-torch_load(latest,device='cpu');completed<-s$epoch;rm(s);gc()}
 start<-proc.time()[['elapsed']];if(completed<10L)cloudweaverR:::train_pointnext(model,prepared$datasets$train,prepared$datasets$validation,epochs=10L,lr=.001,min_lr=1e-5,batch_size=2L,class_weights=prepared$class_weights,augment=FALSE,label_smoothing=.2,seed=2026L,checkpoint_dir=directory,resume=if(completed)latest else NULL)
 training_seconds<-proc.time()[['elapsed']]-start;rm(model);gc();s<-torch_load(latest,device='cpu');stopifnot(s$epoch==10L);rm(s);gc()
 best_path<-file.path(directory,'best.pt');best<-cloudweaverR:::load_pointnext(best_path,'cuda',resume=TRUE);model<-best$model;best_epoch<-best$state$epoch;rm(best);gc()
 metrics<-evaluate_pointnext(model,prepared$datasets$validation);.s12_atomic(metrics,file.path(.s12_run,'validation-metrics.rds'));write.csv(metrics$per_class,file.path(.s12_run,'validation-per-class.csv'),row.names=FALSE)
 message('SHAPE12 TEN EPOCHS COMPLETE; BEST ',best_epoch,' F1 ',metrics$macro['F1'],' IoU ',metrics$macro['IoU'])
 b<-readRDS(prepared$datasets$validation$blocks[[1]]);invisible(cloudweaverR:::predict_pointnext(model,b$xyz,b$features));rm(b);gc();cuda_synchronize()
 target<-manifest$path[manifest$tile==.s12_target];start<-proc.time()[['elapsed']]
 prediction<-cloudweaverR:::predict_pointnext_las(model,target,file.path(.s12_run,'prediction',.s12_target),point_budget=4096L,read_points=16384L,memory_budget_mb=256,batch_size=2L,spatial_votes=3L)
 cuda_synchronize();prediction_seconds<-proc.time()[['elapsed']]-start
 source<-.s12_sources$path[.s12_sources$tile==.s12_target];n<-.s12_sources$points[.s12_sources$tile==.s12_target];stopifnot(prediction$points==n,prediction$min_coverage==3L)
 output<-file.path(.s12_work,'segmented',paste0(.s12_target,'_shape12_balanced_10ep_segmented.laz'));start<-proc.time()[['elapsed']]
 if(file.exists(output)){provenance<-readRDS(paste0(output,'.rds'));stopifnot(provenance$all_points_audited,identical(provenance$predictions_sha256,digest::digest(file=prediction$output,algo='sha256')))}else provenance<-cloudweaverR:::pointnext_write_segmented_las(source,prediction$output,output,classes=model$config$classes)
 result<-list(protocol=.s12_protocol,completed_epochs=10L,best_epoch=best_epoch,checkpoint=normalizePath(best_path,winslash='/'),checkpoint_sha256=digest::digest(file=best_path,algo='sha256'),validation=metrics,initial_validation=readRDS(initial_path),training_seconds_this_invocation=training_seconds,prediction_seconds=prediction_seconds,export_audit_seconds=proc.time()[['elapsed']]-start,prediction=prediction,output=provenance,backend=cloudweaverR:::cloudweaver_backend_info())
 .s12_atomic(result,file.path(.s12_run,'complete.rds'));.s12_atomic(provenance$metrics,file.path(.s12_run,'requested-tile-metrics.rds'));write.csv(provenance$metrics$per_class,file.path(.s12_run,'requested-tile-per-class.csv'),row.names=FALSE)
 message('SHAPE12 COMPLETE ',output);print(provenance$metrics)
}
phase<-.s12_arg('phase','init')
if(phase=='features').s12_features(as.integer(.s12_arg('part','1')),as.integer(.s12_arg('parts','1')))
if(phase=='train').s12_train_predict()
if(phase=='all'){.s12_features();.s12_train_predict()}
if(!phase%in%c('init','features','train','all'))stop('Unknown shape12 phase')
