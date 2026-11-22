base <- 'C:/GitHubRepos/scansect_github/.codex-cloudweaver/arbor-work/offline-installation-0.3.1-final/0.3.1'
lib <- 'C:/GitHubRepos/scansect_github/.codex-cloudweaver/arbor-work/wui-final-library'
.libPaths(c(lib,file.path(base,'library'),.libPaths()))
Sys.setenv(R_LIBS=paste(.libPaths(),collapse=.Platform$path.sep),TORCH_HOME=file.path(base,'torch-runtime'),POINTNEXT_NATIVE_DLL=file.path(lib,'cloudweaverR/native/win-x64/pointnext_native.dll'))
library(cloudweaverR);library(torch);library(lidR)
torch_set_num_threads(8L)
root<-'E:/lidar_temp/cloudweaverR-work/wui-geometry12-raw-audit'
dir.create(root,recursive=TRUE,showWarnings=FALSE)
prepared<-readRDS('E:/lidar_temp/cloudweaverR-work/wui-geometry12-100/datasets.rds')
source_row<-prepared$config$source[prepared$config$source$partition=='validation',]
source_row<-source_row[which.min(source_row$points),]
tile<-source_row$tile
stopifnot(!tile %in% prepared$datasets$train$sites)
checkpoint<-'E:/lidar_temp/cloudweaverR-work/wui-geometry12-100/checkpoints/best.pt'
model<-cloudweaver_load_model(checkpoint,'cuda');schema<-model$config$feature_schema
stopifnot(identical(schema,prepared$datasets$validation$feature_schema),identical(as.integer(model$config$classes),1:8))
ns<-asNamespace('cloudweaverR');batch<-get('.predict_batch',ns)
metric<-function(truth,label){ok<-truth %in% 1:8;cm<-table(factor(truth[ok],levels=1:8),factor(label[ok],levels=1:8));union<-rowSums(cm)+colSums(cm)-diag(cm);list(points=sum(ok),accuracy=sum(diag(cm))/sum(cm),macro_IoU=mean(diag(cm)[union>0]/union[union>0]),IoU=as.numeric(ifelse(union>0,diag(cm)/union,NA)),confusion=unclass(cm))}
save_json<-function(x,name)jsonlite::write_json(x,file.path(root,name),auto_unbox=TRUE,pretty=TRUE,digits=12,na='null')
manifest<-readRDS('E:/lidar_temp/DALESObjects/dales-work/converted/manifest.rds')
raw_path<-manifest$path[match(tile,manifest$tile)]
cat('Selected held-out tile',tile,'with',source_row$points,'points\n')
raw<-readLAS(raw_path);truth<-as.integer(raw$SemClass)
stopifnot(nrow(raw@data)==source_row$points,all(raw$PointID==seq_len(nrow(raw@data))))
# Remove all reference-label and cached-feature extras before public inference.
clean_path<-file.path(root,paste0(tile,'_raw.laz'))
if(!file.exists(clean_path))get('.cloudweaver_write_las',ns)(raw,clean_path,public=TRUE)
rm(raw);gc()
clean<-readLAS(clean_path)
stopifnot(!any(c('SemClass','InsClass','PointID','hag','pred_label') %in% names(clean@data)))
cat('Recomputing native deployment features from the clean raw LAZ\n')
fresh<-cloudweaverR:::cloudweaver_features(clean,model,threads=8L,max_points=20000000)
fresh_path<-file.path(root,'fresh-features.las')
if(!file.exists(fresh_path))get('.cloudweaver_write_las',ns)(fresh,fresh_path)
rm(fresh,clean);gc()
read_features<-get('.dales_read_feature_data',ns)
old<-read_features(source_row$path,schema$names,schema=schema)
new<-read_features(fresh_path,schema$names,schema=schema)
stopifnot(nrow(old)==length(truth),nrow(new)==length(truth))
feature_report<-do.call(rbind,lapply(schema$names,function(name){delta<-abs(old[[name]]-new[[name]]);data.frame(feature=name,max_abs=max(delta),mean_abs=mean(delta),fraction_over_1e_5=mean(delta>1e-5),old_min=min(old[[name]]),old_max=max(old[[name]]),new_min=min(new[[name]]),new_max=max(new[[name]]))}))
write.csv(feature_report,file.path(root,'feature-parity.csv'),row.names=FALSE);print(feature_report)
paths<-prepared$datasets$validation$blocks[prepared$datasets$validation$sites==tile]
blocks<-lapply(paths,readRDS)
ids<-integer();labels<-integer();fresh_labels<-integer();targets<-integer();max_probability_delta<-0;max_cached_crop_delta<-0
for(start in seq(1,length(blocks),by=8L)) {
  subset<-blocks[start:min(length(blocks),start+7L)]
  originals<-lapply(subset,function(b)list(xyz=b$xyz,features=b$features))
  rebuilt<-lapply(subset,function(b){i<-as.integer(b$point_id);cached<-as.matrix(old[i,schema$names,with=FALSE]);max_cached_crop_delta<<-max(max_cached_crop_delta,max(abs(cached-b$features)));list(xyz=as.matrix(new[i,c('X','Y','Z'),with=FALSE]),features=as.matrix(new[i,schema$names,with=FALSE]))})
  a<-batch(model,originals);b<-batch(model,rebuilt)
  for(j in seq_along(subset)){mask<-subset[[j]]$supervise;ids<-c(ids,as.integer(subset[[j]]$point_id[mask]));targets<-c(targets,subset[[j]]$labels[mask]);labels<-c(labels,max.col(a[[j]],ties.method='first')[mask]);fresh_labels<-c(fresh_labels,max.col(b[[j]],ties.method='first')[mask]);max_probability_delta<-max(max_probability_delta,max(abs(a[[j]]-b[[j]])))}
}
stopifnot(!anyDuplicated(ids),identical(targets,truth[ids]))
# Fixed crop translation probes global-coordinate centering separately from crop selection.
b<-blocks[[1]];shift<-c(-1414000,1474000,1600)
translated<-b;translated$xyz<-sweep(b$xyz,2,shift,'+');translated$features[,1:3]<-sweep(b$features[,1:3],2,shift,'+')
pa<-cloudweaverR:::predict_pointnext(model,b$xyz,b$features)$probabilities
pb<-cloudweaverR:::predict_pointnext(model,translated$xyz,translated$features)$probabilities
report<-list(tile=tile,checkpoint_sha256=digest::digest(file=checkpoint,algo='sha256'),classes=cloudweaverR:::pointnext_dales_classes(),predictors=schema$names,held_out=TRUE,points=length(truth),validation_crops=length(blocks),cached_crop_feature_max_difference=max_cached_crop_delta,
 saved_crop_metrics=metric(targets,labels),fresh_features_same_crop_metrics=metric(targets,fresh_labels),same_crop_label_agreement=mean(labels==fresh_labels),same_crop_max_probability_difference=max_probability_delta,
 translated_crop_label_agreement=mean(max.col(pa,ties.method='first')==max.col(pb,ties.method='first')),translated_crop_max_probability_difference=max(abs(pa-pb)))
save_json(report,'controlled-audit.json');saveRDS(list(ids=ids,targets=targets,labels=labels,fresh_labels=fresh_labels),file.path(root,'controlled-predictions.rds'))
cat('Controlled audit complete. Starting full raw-file deployment.\n');print(report[c('saved_crop_metrics','fresh_features_same_crop_metrics','same_crop_label_agreement')])
rm(old,new,blocks);gc()
output<-file.path(root,paste0(tile,'_geometry12_semantic.laz'))
t<-proc.time()[['elapsed']]
result<-cloudweaverR:::cloudweaver_predict_file(clean_path,model,output=output,work_dir=file.path(root,'deployment'),threads=8L,max_points=20000000,batch_size=8L,spatial_votes=3L)
report$full_processing_seconds<-proc.time()[['elapsed']]-t
stopifnot(nrow(result@data)==length(truth))
report$full_tile_metrics<-metric(truth,result$pred_label)
report$deployment_on_validation_points<-metric(targets,result$pred_label[ids])
report$deployment_vs_saved_crop_agreement<-mean(result$pred_label[ids]==labels)
report$deployment_confidence_mean<-mean(result$pred_conf)
report$deployment_fraction_below_0_6<-mean(result$pred_conf<.6)
report$output<-output
save_json(report,'complete-audit.json')
cat('FULL RAW-LAZ AUDIT COMPLETE\n');print(report[c('full_tile_metrics','deployment_on_validation_points','deployment_vs_saved_crop_agreement')])
