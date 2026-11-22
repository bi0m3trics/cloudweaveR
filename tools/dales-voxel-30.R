# Reproducible R-only DALES voxel adaptation. Configure R libraries/runtime first.
library(cloudweaverR);library(torch);library(lidR)
torch_set_num_threads(4);lidR::set_lidr_threads(8)
.v30_atomic<-getFromNamespace('.atomic_rds','cloudweaverR')
.v30_write<-getFromNamespace('.cloudweaver_write_las','cloudweaverR')
.v30_arg<-function(name,default){a<-commandArgs(TRUE);x<-a[startsWith(a,paste0('--',name,'='))];if(length(x))substring(x[1],nchar(name)+4L)else default}
.v30_work<-normalizePath(Sys.getenv('POINTNEXT_DALES_WORK','dales-work'),winslash='/')
.v30_run<-file.path(.v30_work,'voxel020-30-v1');dir.create(.v30_run,recursive=TRUE,showWarnings=FALSE)
.v30_target<-'5175_54395_new'
.v30_contract<-list(version=1L,size=.20,origin=c(0,0,0),features='voxel',representative='nearest_center',ties='first_original_row')
.v30_initial<-file.path(.v30_work,'intensity-100-v1/model/best.pt')
.v30_base<-cloudweaver_load_model(.v30_initial,'cpu')
.v30_sources<-readRDS(file.path(.v30_work,'converted/manifest.rds'))
.v30_sources<-.v30_sources[.v30_sources$split=='train'|.v30_sources$tile==.v30_target,]
.v30_config<-list(version=1L,epochs=30L,initial_checkpoint=.v30_initial,initial_sha256=digest::digest(file=.v30_initial,algo='sha256'),initial_epoch=81L,voxel=.v30_contract,preprocessing=.v30_base$config$feature_schema$preprocessing,seed=2026L,lr=.001,min_lr=1e-5,weight_decay=1e-4,batch_size=2L,banks=3L,crops_per_tile=32L,validation_crops_per_tile=64L,point_budget=4096L,loss='ce',label_smoothing=.2,augment=FALSE,selection_metric='IoU',target=.v30_target,sources=.v30_sources)
.v30_cfg_path<-file.path(.v30_run,'protocol.rds')
if(file.exists(.v30_cfg_path)){stopifnot(identical(readRDS(.v30_cfg_path),.v30_config))}else .v30_atomic(.v30_config,.v30_cfg_path)
.v30_feature_dir<-file.path(.v30_run,'features');dir.create(.v30_feature_dir,showWarnings=FALSE)
.v30_software<-vapply(c('lidR','rlas','RCSF','RcppEigen'),function(p)as.character(packageVersion(p)),character(1))
.v30_software_path<-file.path(.v30_feature_dir,'software.rds')
if(file.exists(.v30_software_path)){stopifnot(identical(readRDS(.v30_software_path),.v30_software))}else .v30_atomic(.v30_software,.v30_software_path)

.v30_features<-function(part=1L,parts=1L) {
 for(i in which((seq_len(nrow(.v30_sources))-1L)%%parts==part-1L)) {
  row<-.v30_sources[i,];directory<-file.path(.v30_feature_dir,row$split);dir.create(directory,recursive=TRUE,showWarnings=FALSE)
  destination<-file.path(directory,paste0(row$tile,'.las'));marker<-paste0(destination,'.rds')
  source_hash<-digest::digest(file=row$path,algo='sha256')
  feature_config<-.v30_config$preprocessing;feature_config$voxel_contract<-.v30_contract
  stamp<-list(config=feature_config,source=source_hash,software=.v30_software)
  if(file.exists(destination)&&file.exists(marker)) {
   stopifnot(identical(readRDS(marker)$stamp,stamp));message('voxel features cached ',row$tile);next
  }
  start<-proc.time()[['elapsed']];message('VOXEL FEATURE START ',i,'/',nrow(.v30_sources),' ',row$tile,' ',Sys.time())
  las<-lidR::readLAS(row$path);n<-nrow(las@data);stopifnot(n==row$points,all(las$PointID==seq_len(n)))
  mapping<-cloudweaverR:::cloudweaver_voxel_sample(as.matrix(las@data[,c('X','Y','Z'),with=FALSE]),.v30_contract$size,.v30_contract$origin)
  ids<-mapping$representative;sampled<-las[ids,];sampled<-lidR::remove_lasattribute(sampled,'PointID')
  sampled<-lidR::add_lasattribute_manual(sampled,as.double(ids),'SourcePointID','Original pre-voxel row ordinal','double')
  sampled<-lidR::add_lasattribute_manual(sampled,as.double(seq_along(ids)),'PointID','Sequential voxel record ordinal','double')
  if(row$tile==.v30_target) {
   mapping$source_sha256<-source_hash;mapping$original_points<-n
   .v30_atomic(mapping,file.path(.v30_run,'target-map.rds'))
  }
  sampling_seconds<-proc.time()[['elapsed']]-start
  stats<-list(original_points=n,representatives=length(ids),max_distance=mapping$max_distance,original_class_counts=tabulate(las$SemClass,nbins=8),representative_class_counts=tabulate(sampled$SemClass,nbins=8))
  rm(las,mapping,ids);gc()
  message('VOXEL RETAINED ',row$tile,' ',stats$representatives,'/',n,'; recomputing ground/HAG/k20')
  features<-cloudweaverR:::cloudweaver_features(sampled,.v30_base,threads=8L);rm(sampled);gc()
  stopifnot(all(is.finite(features$hag)),all(features$RawIntensity==features$Intensity),all(features$PointID==seq_len(nrow(features@data))))
  geometry_seconds<-proc.time()[['elapsed']]-start-sampling_seconds
  temporary<-paste0(destination,'.tmp.las');.v30_write(features,temporary)
  if(file.exists(destination))unlink(destination)
  if(!file.rename(temporary,destination))stop('Voxel feature commit failed')
  info<-list(stamp=stamp,output=normalizePath(destination,winslash='/'),points=nrow(features@data),stats=stats,timing=list(sampling=sampling_seconds,features=geometry_seconds,total=proc.time()[['elapsed']]-start),sha256=digest::digest(file=destination,algo='sha256'))
  .v30_atomic(info,marker);rm(features);gc()
  message('VOXEL FEATURE COMPLETE ',row$tile,' ',round(info$timing$total,1),' s ',Sys.time())
 }
}

.v30_train_predict<-function() {
 files<-lapply(seq_len(nrow(.v30_sources)),function(i){row<-.v30_sources[i,];p<-file.path(.v30_feature_dir,row$split,paste0(row$tile,'.las'));stopifnot(file.exists(p),file.exists(paste0(p,'.rds')));m<-readRDS(paste0(p,'.rds'));data.frame(split=row$split,tile=row$tile,points=m$points,path=p,seconds=m$timing$total)})
 manifest<-do.call(rbind,files);.v30_atomic(manifest,file.path(.v30_feature_dir,'manifest.rds'));write.csv(manifest,file.path(.v30_feature_dir,'manifest.csv'),row.names=FALSE)
 schema<-cloudweaverR:::pointnext_dales_schema(include_intensity=TRUE)
 prepared<-cloudweaverR:::pointnext_prepare_dales_experiment(.v30_feature_dir,file.path(.v30_run,'crops'),banks=3L,crops_per_tile=32L,validation_crops_per_tile=64L,seed=2026L,feature_schema=schema)
 previous<-readRDS(file.path(.v30_work,'intensity-100-v1/crops/datasets.rds'))
 stopifnot(identical(sort(unique(previous$datasets$train$sites)),sort(unique(prepared$datasets$train$sites))),identical(sort(unique(previous$datasets$validation$sites)),sort(unique(prepared$datasets$validation$sites))))
 rm(previous);gc()
 model<-cloudweaver_load_model(.v30_initial,'cuda')
 model$config$feature_schema<-prepared$config$schema;model$config$voxel_contract<-.v30_contract
 model$config$adaptation<-list(initial_sha256=.v30_config$initial_sha256,initial_epoch=81L,kind='voxel-finetune',epochs=30L)
 stopifnot(identical(model$config$crop_contract,prepared$contract),model$config$crop_point_budget==4096L)
 initial_metrics_path<-file.path(.v30_run,'initial-voxel-validation.rds')
 if(!file.exists(initial_metrics_path)) {
  initial_metrics<-evaluate_pointnext(model,prepared$datasets$validation);.v30_atomic(initial_metrics,initial_metrics_path)
  message('INITIAL VOXEL VALIDATION macro F1 ',initial_metrics$macro['F1'],' mIoU ',initial_metrics$macro['IoU'])
 }
 checkpoint_dir<-file.path(.v30_run,'model');latest<-file.path(checkpoint_dir,'latest.pt');completed<-0L
 if(file.exists(latest)){s<-torch_load(latest,device='cpu');completed<-s$epoch;rm(s);gc()}
 start<-proc.time()[['elapsed']]
 if(completed<30L)cloudweaverR:::train_pointnext(model,prepared$datasets$train,prepared$datasets$validation,epochs=30L,lr=.001,min_lr=1e-5,batch_size=2L,class_weights=prepared$class_weights,augment=FALSE,label_smoothing=.2,loss='ce',seed=2026L,checkpoint_dir=checkpoint_dir,resume=if(completed)latest else NULL)
 training_seconds<-proc.time()[['elapsed']]-start
 rm(model);gc();state<-torch_load(latest,device='cpu');stopifnot(state$epoch==30L);rm(state);gc()
 best_path<-file.path(checkpoint_dir,'best.pt');best<-cloudweaverR:::load_pointnext(best_path,'cuda',resume=TRUE);model<-best$model;best_epoch<-best$state$epoch;rm(best);gc()
 validation<-evaluate_pointnext(model,prepared$datasets$validation);.v30_atomic(validation,file.path(.v30_run,'validation-metrics.rds'));write.csv(validation$per_class,file.path(.v30_run,'validation-per-class.csv'),row.names=FALSE)
 message('30-EPOCH TRAINING COMPLETE; BEST EPOCH ',best_epoch,' F1 ',validation$macro['F1'],' IoU ',validation$macro['IoU'])
 target_path<-manifest$path[manifest$tile==.v30_target];warm<-readRDS(prepared$datasets$validation$blocks[[1]])
 invisible(cloudweaverR:::predict_pointnext(model,warm$xyz,warm$features));rm(warm);gc();cuda_synchronize()
 start<-proc.time()[['elapsed']]
 prediction<-cloudweaverR:::predict_pointnext_las(model,target_path,file.path(.v30_run,'prediction',.v30_target),point_budget=4096L,read_points=32768L,memory_budget_mb=256,batch_size=2L,spatial_votes=3L)
 cuda_synchronize();prediction_seconds<-proc.time()[['elapsed']]-start
 stopifnot(prediction$min_coverage==3L)
 mapping<-readRDS(file.path(.v30_run,'target-map.rds'));nrep<-length(mapping$representative)
 stopifnot(prediction$points==nrep)
 labels<-integer(nrep);confidence<-numeric(nrep);input<-file(prediction$output,'rt');header<-readLines(input,1);count<-0L
 repeat {
  lines<-readLines(input,32768L);if(!length(lines))break
  d<-read.csv(text=paste(c(header,lines),collapse='\n'),colClasses='character');ids<-as.numeric(d$point_id);p<-as.integer(d$label);prob<-as.numeric(d$confidence)
  stopifnot(all(ids==count+seq_len(nrow(d))),all(p%in%1:8),all(is.finite(prob)),all(prob>=0&prob<=1),all(as.numeric(d$coverage)==3))
  labels[ids]<-p;confidence[ids]<-prob;count<-count+nrow(d)
 }
 close(input);stopifnot(count==nrep)
 full_csv<-file.path(.v30_run,'full-resolution-predictions.csv');temporary<-paste0(full_csv,'.tmp');con<-file(temporary,'wt');written<-FALSE
 source<-.v30_sources$path[.v30_sources$tile==.v30_target];source_hash<-digest::digest(file=source,algo='sha256');stopifnot(identical(mapping$source_sha256,source_hash))
 for(start in seq(1,mapping$original_points,by=32768L)) {
  ids<-start:min(start+32767L,mapping$original_points);m<-mapping$map[ids];rep_id<-mapping$representative[m]
  d<-data.frame(source_id=source_hash,point_id=format(ids,scientific=FALSE,trim=TRUE),label=labels[m],confidence=confidence[m],coverage=3L,pred_direct=as.integer(ids==rep_id),pred_rep_id=rep_id)
  write.table(d,con,sep=',',row.names=FALSE,col.names=!written,append=written,quote=TRUE);written<-TRUE
 }
 close(con);if(file.exists(full_csv))unlink(full_csv);if(!file.rename(temporary,full_csv))stop('Full-resolution sidecar commit failed')
 output<-file.path(.v30_work,'segmented',paste0(.v30_target,'_voxel020_30ep_segmented.laz'))
 start<-proc.time()[['elapsed']]
 if(file.exists(output)) {
  provenance<-readRDS(paste0(output,'.rds'));stopifnot(provenance$all_points_audited,identical(provenance$predictions_sha256,digest::digest(file=full_csv,algo='sha256')),identical(provenance$output_sha256,digest::digest(file=output,algo='sha256')))
 }else provenance<-cloudweaverR:::pointnext_write_segmented_las(source,full_csv,output,classes=model$config$classes)
 result<-list(protocol=.v30_config,completed_epochs=30L,best_epoch=best_epoch,checkpoint=normalizePath(best_path,winslash='/'),checkpoint_sha256=digest::digest(file=best_path,algo='sha256'),initial_validation=readRDS(initial_metrics_path),validation=validation,training_seconds_this_invocation=training_seconds,prediction_seconds=prediction_seconds,output_seconds=proc.time()[['elapsed']]-start,prediction=prediction,original_points=mapping$original_points,representatives=nrep,max_distance=mapping$max_distance,coverage=1,output=provenance,backend=cloudweaverR:::cloudweaver_backend_info())
 .v30_atomic(result,file.path(.v30_run,'complete.rds'));.v30_atomic(provenance$metrics,file.path(.v30_run,'requested-tile-metrics.rds'));write.csv(provenance$metrics$per_class,file.path(.v30_run,'requested-tile-per-class.csv'),row.names=FALSE)
 original<-readRDS(file.path(.v30_work,'intensity-100-v1/requested-tile-metrics.rds'))
 report<-c('# DALES 20 cm voxel adaptation: 30 epochs','',sprintf('Best fine-tuning epoch: %d; initialized from the raw-cloud epoch-81 checkpoint. Fresh AdamW optimizer, LR 0.001 cosine to 1e-5, smoothing 0.2, batch two, no augmentation. Same 23/6 site split, three crop banks, intensity and XYZ/HAG/k20 anisotropy/normals. This is fine-tuning, not a controlled from-scratch voxel ablation.',best_epoch),'','Voxel width 0.20 m in XYZ, fixed origin (0,0,0), actual point nearest cell center, earliest row on ties. Ground, HAG and k20 geometry are recomputed after voxelization for training, validation and prediction. Network grouping radius stays 3 m; 8 m square cores/8 m context cylinders and 4096-point inputs stay fixed. Best checkpoint selected only by voxel validation macro IoU. The target test tile is evaluated after checkpoint selection.', '',sprintf('Sampled voxel validation: initial F1 %.4f / IoU %.4f; best fine-tuned F1 %.4f / IoU %.4f. Targets differ from previous raw validation crops; compare adaptation on the same voxel validation set, not raw versus voxel crop scores.',result$initial_validation$macro['F1'],result$initial_validation$macro['IoU'],validation$macro['F1'],validation$macro['IoU']),'','| Full original target cloud | Accuracy | Macro F1 | Mean IoU |','|---|---:|---:|---:|',sprintf('| Previous raw model | %.4f | %.4f | %.4f |',original$accuracy,original$macro['F1'],original$macro['IoU']),sprintf('| Voxel-adapted model | %.4f | %.4f | %.4f |',provenance$metrics$accuracy,provenance$metrics$macro['F1'],provenance$metrics$macro['IoU']),'',sprintf('Original points %d; predicted representatives %d; every original point maps to its own voxel representative. Maximum mapping distance %.4f m. Representative probabilities averaged across three context votes before labels/confidence are propagated. pred_label is written to the original full-resolution LAS records; original coordinates/attributes are audited after LAZ roundtrip. Full-resolution CSV additionally records confidence, direct/inherited status and representative IDs.',mapping$original_points,nrep,mapping$max_distance),'',paste('Output:',provenance$output),paste('Checkpoint:',result$checkpoint),paste('Checkpoint SHA256:',result$checkpoint_sha256),'','One test tile only; other domains/sensors/densities, the complete official test set, repeated seeds and another computer remain unverified. Additional fine-tuning, new crops and changed feature preprocessing also affect results; the difference cannot be attributed solely to voxel width. Original checkpoints and earlier segmented output were preserved.')
 writeLines(report,file.path(.v30_run,'REPORT.md'));message('VOXEL RUN COMPLETE ',output);print(provenance$metrics)
}
phase<-.v30_arg('phase','all')
if(phase=='features').v30_features(as.integer(.v30_arg('part','1')),as.integer(.v30_arg('parts','1')))
if(phase=='train').v30_train_predict()
if(phase=='all'){.v30_features();.v30_train_predict()}
if(!phase%in%c('init','features','train','all'))stop('Unknown workflow phase')
