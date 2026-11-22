# Run from the package source root after configuring R torch and native DLL.
library(cloudweaverR);library(torch)
cloudweaverR:::pointnext_native_load();torch_set_num_threads(4)
work<-Sys.getenv('POINTNEXT_DALES_WORK','../dales-work')
experiment<-file.path(work,'experiments-v1');dir.create(experiment,recursive=TRUE,showWarnings=FALSE)
prepared<-cloudweaverR:::pointnext_prepare_dales_experiment(file.path(work,'features'),file.path(experiment,'crops'),banks=3,crops_per_tile=32,validation_crops_per_tile=64,seed=2026)
stopifnot(length(unique(prepared$datasets$train$sites))==23,length(unique(prepared$datasets$validation$sites))==6)
validation_support<-Reduce('+',lapply(prepared$datasets$validation$blocks,function(path){b<-readRDS(path);tabulate(b$labels[b$supervise],nbins=8)}))
stopifnot(all(validation_support>0))
write.csv(data.frame(class=1:8,validation_support=validation_support,training_bank_target_count=prepared$training_target_counts,weight=prepared$class_weights),file.path(experiment,'class-support.csv'),row.names=FALSE)
trials<-data.frame(id=c('control_fixed_bank','varied_banks','less_smoothing','geometric_augmentation','ce_lovasz','focal'),cycle=c(FALSE,TRUE,TRUE,TRUE,TRUE,TRUE),loss=c('ce','ce','ce','ce','ce_lovasz','focal'),smoothing=c(.2,.2,.05,.05,.05,0),augmentation=c(FALSE,FALSE,FALSE,TRUE,TRUE,TRUE),radius='fixed',stringsAsFactors=FALSE)
initial_epochs<-5L
protocol<-list(version=1L,trials=trials,initial_epochs=initial_epochs,confirmation_epochs=10L,schedule_horizon=100L,seed=2026,batch_size=2L,crop_config=prepared$config,selection='validation macro IoU; no test evaluation',hierarchical='repeat best fixed-radius configuration with doubling radii ending at3m',confirmation='extend top two screening recipes to10 epochs')
protocol_path<-file.path(experiment,'protocol.rds')
if(file.exists(protocol_path)){stopifnot(identical(readRDS(protocol_path),protocol))}else saveRDS(protocol,protocol_path)
historical_path<-file.path(work,'model','best.pt')
if(file.exists(historical_path)&&!file.exists(file.path(experiment,'historical-validation.rds'))) {
 historical<-cloudweaverR:::load_pointnext(historical_path,'cuda');historical_metrics<-evaluate_pointnext(historical,prepared$datasets$validation)
 saveRDS(list(metrics=historical_metrics,checkpoint_sha256=digest::digest(file=historical_path,algo='sha256'),validation_signature=prepared$datasets$validation$signature),file.path(experiment,'historical-validation.rds'));rm(historical);gc()
}
results<-list()
run_trial<-function(spec,target_epochs=initial_epochs) {
 folder<-file.path(experiment,'trials',spec$id);dir.create(folder,recursive=TRUE,showWarnings=FALSE)
 training<-prepared$datasets$train;if(!spec$cycle)training$banks<-NULL
 aug<-if(spec$augmentation)list(mode='rigid_scale',yaw=TRUE,scale=c(.9,1.1))else FALSE
 set.seed(2026);torch_manual_seed(2026)
 model<-cloudweaverR:::pointnext_dales_s(device='cuda',radius_schedule=spec$radius,feature_schema=prepared$config$schema,crop_contract=prepared$contract)
 latest<-file.path(folder,'latest.pt');completed<-0L
 if(file.exists(latest)){state<-torch_load(latest,device='cpu');completed<-state$epoch;rm(state);gc()}
 message('TRIAL ',spec$id,' target ',target_epochs,' epochs; completed ',completed)
 if(completed<target_epochs)cloudweaverR:::train_pointnext(model,training,prepared$datasets$validation,epochs=100,max_epochs_this_run=target_epochs-completed,batch_size=2,class_weights=prepared$class_weights,augment=aug,label_smoothing=spec$smoothing,loss=spec$loss,seed=2026,checkpoint_dir=folder,resume=if(completed)latest else NULL)
 rm(model);gc()
 best<-cloudweaverR:::load_pointnext(file.path(folder,'best.pt'),'cuda',resume=TRUE)
 metrics<-evaluate_pointnext(best$model,prepared$datasets$validation)
 saveRDS(metrics,file.path(folder,'validation-metrics.rds'));utils::write.csv(metrics$per_class,file.path(folder,'validation-per-class.csv'),row.names=FALSE)
 out<-data.frame(id=spec$id,epochs=target_epochs,best_epoch=best$state$epoch,macro_F1=unname(metrics$macro['F1']),mIoU=unname(metrics$macro['IoU']),accuracy=metrics$accuracy,loss=spec$loss,smoothing=spec$smoothing,augmentation=spec$augmentation,cycle=spec$cycle,radius=spec$radius,checkpoint=normalizePath(file.path(folder,'best.pt'),winslash='/'))
 rm(best);gc();out
}
for(i in seq_len(nrow(trials))) {
 results[[length(results)+1L]]<-run_trial(trials[i,])
 utils::write.csv(do.call(rbind,results),file.path(experiment,'validation-screening.csv'),row.names=FALSE)
}
scores<-do.call(rbind,results);winner<-which.max(scores$mIoU)
hierarchical<-trials[match(scores$id[winner],trials$id),];hierarchical$id<-'hierarchical_best_fixed_recipe';hierarchical$radius<-'hierarchical'
results[[length(results)+1L]]<-run_trial(hierarchical)
scores<-do.call(rbind,results);utils::write.csv(scores,file.path(experiment,'validation-screening.csv'),row.names=FALSE)
specifications<-rbind(trials,hierarchical);confirm<-order(-scores$mIoU,-scores$macro_F1,scores$id)[1:2];confirmed<-list()
for(i in confirm) {
 confirmed[[length(confirmed)+1L]]<-run_trial(specifications[match(scores$id[i],specifications$id),],10L)
 utils::write.csv(do.call(rbind,confirmed),file.path(experiment,'validation-confirmation.csv'),row.names=FALSE)
}
confirmation<-do.call(rbind,confirmed);selected<-confirmation[order(-confirmation$mIoU,-confirmation$macro_F1)[1],]
saveRDS(list(selected=selected,screening=scores,confirmation=confirmation,protocol=protocol,hierarchical_parent=trials[match(scores$id[winner],trials$id),]),file.path(experiment,'selection.rds'))
print(scores);print(confirmation);cat('Validation screening and ten-epoch confirmation complete; official test tiles were not evaluated.\n')
