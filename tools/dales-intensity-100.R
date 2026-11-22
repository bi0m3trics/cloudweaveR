# Native R-only workflow. Configure torch, library paths and native DLL first.
library(cloudweaverR);library(torch)
cloudweaverR:::pointnext_native_load();torch_set_num_threads(4)
work<-Sys.getenv('POINTNEXT_DALES_WORK','../dales-work')
run<-file.path(work,'intensity-100-v1');dir.create(run,recursive=TRUE,showWarnings=FALSE)
target<-'5175_54395_new'
source_las<-file.path(work,'converted','test',paste0(target,'.las'))
feature_laz<-file.path(work,'features','test',paste0(target,'.laz'))
stopifnot(file.exists(source_las),file.exists(feature_laz))
# Inspect conversion provenance, never semantic labels, for the intensity range.
metadata<-readRDS(file.path(work,'converted','manifest.rds'))
for(path in metadata$path[metadata$split=='train']) {
 range<-readRDS(paste0(path,'.rds'))$stats$intensity_range
 stopifnot(length(range)==2,all(is.finite(range)),range[1]>=0,range[2]<=65535)
}
schema<-cloudweaverR:::pointnext_dales_schema(include_intensity=TRUE,intensity_scale=65535)
prepared<-cloudweaverR:::pointnext_prepare_dales_experiment(file.path(work,'features'),file.path(run,'crops'),banks=3L,crops_per_tile=32L,validation_crops_per_tile=64L,seed=2026L,feature_schema=schema)
stopifnot(length(unique(prepared$datasets$train$sites))==23,length(unique(prepared$datasets$validation$sites))==6,length(prepared$datasets$train$banks)==3)
protocol<-list(version=1L,epochs=100L,seed=2026L,loss='ce',label_smoothing=.2,augment=FALSE,batch_size=2L,lr=.01,weight_decay=1e-4,radius=3,prediction_votes=3L,crop_config=prepared$config,target=target,source_sha256=digest::digest(file=source_las,algo='sha256'),feature_sha256=digest::digest(file=feature_laz,algo='sha256'))
protocol_path<-file.path(run,'protocol.rds')
if(file.exists(protocol_path)){stopifnot(identical(readRDS(protocol_path),protocol))}else saveRDS(protocol,protocol_path)
cat('INTENSITY RUN: 100 epochs, three training banks, nine channels, three prediction context votes\n')
set.seed(2026);torch_manual_seed(2026)
model<-cloudweaverR:::pointnext_dales_s(radius=3,device='cuda',feature_schema=prepared$config$schema,crop_contract=prepared$contract)
checkpoint_dir<-file.path(run,'model');latest<-file.path(checkpoint_dir,'latest.pt');completed<-0L
if(file.exists(latest)){state<-torch_load(latest,device='cpu');completed<-state$epoch;rm(state);gc()}
training_start<-proc.time()[['elapsed']]
if(completed<100L)cloudweaverR:::train_pointnext(model,prepared$datasets$train,prepared$datasets$validation,epochs=100L,batch_size=2L,class_weights=prepared$class_weights,augment=FALSE,label_smoothing=.2,loss='ce',seed=2026L,checkpoint_dir=checkpoint_dir,resume=if(completed)latest else NULL)
training_seconds<-proc.time()[['elapsed']]-training_start
rm(model);gc()
state<-torch_load(latest,device='cpu');stopifnot(state$epoch==100L);rm(state);gc()
best_path<-file.path(checkpoint_dir,'best.pt');best<-cloudweaverR:::load_pointnext(best_path,'cuda',resume=TRUE)
model<-best$model;best_epoch<-best$state$epoch;rm(best);gc()
metrics<-evaluate_pointnext(model,prepared$datasets$validation)
saveRDS(metrics,file.path(run,'validation-metrics.rds'));utils::write.csv(metrics$per_class,file.path(run,'validation-per-class.csv'),row.names=FALSE)
cat('TRAINING COMPLETE: best epoch',best_epoch,'macro F1',metrics$macro['F1'],'mIoU',metrics$macro['IoU'],'\n')
prediction_dir<-file.path(run,'prediction',target)
warmup<-readRDS(prepared$datasets$validation$blocks[[1]]);invisible(cloudweaverR:::predict_pointnext(model,warmup$xyz,warmup$features));rm(warmup);gc();cuda_synchronize()
prediction_start<-.Call('pn_clock',PACKAGE='cloudweaverR')
prediction<-cloudweaverR:::predict_pointnext_las(model,feature_laz,prediction_dir,point_budget=4096L,read_points=32768L,memory_budget_mb=256,batch_size=2L,spatial_votes=3L)
cuda_synchronize();prediction_seconds<-.Call('pn_clock',PACKAGE='cloudweaverR')-prediction_start
stopifnot(prediction$min_coverage==3)
resources<-list(host=.Call('pn_memory',PACKAGE='cloudweaverR'),gpu=cuda_memory_stats())
output<-file.path(work,'segmented',paste0(target,'_segmented.laz'))
output_start<-proc.time()[['elapsed']]
if(file.exists(output)) {
 provenance<-readRDS(paste0(output,'.rds'))
 stopifnot(provenance$all_points_audited,identical(provenance$source_sha256,protocol$source_sha256),identical(provenance$prediction_source_id,protocol$feature_sha256),identical(provenance$predictions_sha256,digest::digest(file=prediction$output,algo='sha256')),identical(provenance$output_sha256,digest::digest(file=output,algo='sha256')))
}else provenance<-cloudweaverR:::pointnext_write_segmented_las(source_las,prediction$output,output,classes=model$config$classes)
result<-list(protocol=protocol,completed_epochs=100L,best_epoch=best_epoch,checkpoint=normalizePath(best_path,winslash='/'),checkpoint_sha256=digest::digest(file=best_path,algo='sha256'),validation=metrics,training_seconds_this_invocation=training_seconds,prediction_seconds=prediction_seconds,output_seconds=proc.time()[['elapsed']]-output_start,prediction=prediction,resources=resources,output=provenance,backend=cloudweaverR:::pointnext_backend_info())
if(!is.null(provenance$metrics)) {
 saveRDS(provenance$metrics,file.path(run,'requested-tile-metrics.rds'))
 utils::write.csv(provenance$metrics$per_class,file.path(run,'requested-tile-per-class.csv'),row.names=FALSE)
}
saveRDS(result,file.path(run,'complete.rds'))
report<-c('# DALES intensity model: 100 epochs','',paste('Best validation checkpoint epoch:',best_epoch),sprintf('Validation macro F1: %.4f; mIoU: %.4f; accuracy: %.4f.',metrics$macro['F1'],metrics$macro['IoU'],metrics$accuracy),'','These are stratified sampled-core validation metrics, not an official full-cloud benchmark.', '',
 'Nine inputs: XYZ, HAG, anisotropy, three normal components and original RawIntensity / 65535. Missing intensity is an error. No semantic/instance labels enter predictors. Training uses 23 tiles and validation six separate tiles; seed 2026; 100 epochs, batch two, AdamW, initial LR 0.01, cosine horizon 100, label smoothing 0.2 and no augmentation. Three crop banks cycle by epoch.', '',
 'Train and inference geometry: 8 m XY square cores, 8 m context cylinders, 4096-point inputs, at most 2048 core targets, 16384-point context pool, fixed 3 m network ball radii, 32 neighbors, k=20 geometric features. Prediction uses three reproducible context samples per core chunk and averages probabilities. Every original point has coverage three. Sampling uses labels only when choosing training/validation locations; inference never needs labels.', '',
 paste('Output:',provenance$output),paste('Predicted points:',prediction$points),sprintf('Prediction time: %.2f s, including source hashing, decompression when uncached, spooling, inference, probability reduction and CSV writing; prior feature generation and final LAZ export excluded.',prediction_seconds),sprintf('LAZ export and all-point audit: %.2f s.',result$output_seconds),'','pred_label is an unsigned-byte extra dimension using the DALES class codes 1 through 8. Original Classification, SemClass, intensity, coordinates and all other source attributes were preserved and checked for every point after compression/decompression. The original LAS remains unchanged.', '',
 'Only this requested test tile was predicted after selecting the best checkpoint by validation macro IoU. No test labels were used for checkpoint selection. Full official test metrics, multiple-seed comparisons and production qualification remain unverified. The package is research software.')
if(!is.null(provenance$metrics))report<-c(report,'',sprintf('Requested complete test tile macro F1: %.4f; mIoU: %.4f; accuracy: %.4f. This is one requested tile, not the complete official benchmark.',provenance$metrics$macro['F1'],provenance$metrics$macro['IoU'],provenance$metrics$accuracy))
writeLines(report,file.path(run,'REPORT.md'));cat('COMPLETE:',provenance$output,'\n');print(metrics);if(!is.null(provenance$metrics))print(provenance$metrics)
