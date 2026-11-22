# Native R/C++ DALES workflow; run from the cloudweaverR source root.
library(cloudweaverR)
root<-normalizePath('..',winslash='/')
work<-file.path(root,'dales-work')
cloudweaverR:::pointnext_convert_dales(root,file.path(work,'converted'))
cloudweaverR:::pointnext_dales_features(file.path(work,'converted'),file.path(work,'features'),ground_method='csf',k=20,threads=12,hag_method='raster_tin')
prepared<-cloudweaverR:::pointnext_prepare_dales(file.path(work,'features'),file.path(work,'crops'),point_budget=4096,crop_radius=8,crops_per_tile=64,seed=2026)
cloudweaverR:::pointnext_native_load()
set.seed(2026);torch::torch_manual_seed(2026)
model<-cloudweaverR:::pointnext_dales_s(radius=3,device='cuda',feature_schema=prepared$config$schema)
# Initial five epochs retain the100-epoch schedule for subsequent resume.
latest<-file.path(work,'model','latest.pt')
resume<-if(file.exists(latest))latest else NULL
fit<-cloudweaverR:::train_pointnext(model,prepared$datasets$train,prepared$datasets$validation,epochs=100,max_epochs_this_run=5,batch_size=2,class_weights=prepared$class_weights,augment=FALSE,seed=2026,checkpoint_dir=file.path(work,'model'),resume=resume)
saveRDS(fit$history,file.path(work,'model',sprintf('history-through-epoch-%03d.rds',fit$epoch)))
best<-cloudweaverR:::load_pointnext(file.path(work,'model','best.pt'),'cuda')
metrics<-evaluate_pointnext(best,prepared$datasets$test)
saveRDS(metrics,file.path(work,'model','cropped-test-metrics.rds'));print(metrics)
# Large-cloud inference uses all points through the existing streamed LAS/LAZ API:
# predict_pointnext_las(best, 'FEATURE_TILE.laz', 'PREDICTION_RUN', point_budget=4096, batch_size=2)
