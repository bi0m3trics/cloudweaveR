base<-'C:/GitHubRepos/scansect_github/.codex-cloudweaver/arbor-work/offline-installation-0.3.1-final/0.3.1'
lib<-'C:/GitHubRepos/scansect_github/.codex-cloudweaver/arbor-work/wui-final-library'
.libPaths(c(lib,file.path(base,'library'),.libPaths()))
Sys.setenv(R_LIBS=paste(.libPaths(),collapse=.Platform$path.sep),TORCH_HOME=file.path(base,'torch-runtime'),POINTNEXT_NATIVE_DLL=file.path(lib,'cloudweaverR/native/win-x64/pointnext_native.dll'))
library(cloudweaverR);library(torch);torch_set_num_threads(4L)
root<-'E:/lidar_temp/cloudweaverR-work/wui-geometry12-raw-audit'
d<-readRDS('E:/lidar_temp/cloudweaverR-work/wui-geometry12-100/datasets.rds')$datasets$validation
blocks<-lapply(d$blocks[d$sites=='5080_54435_new'],readRDS)
wanted<-sort(unique(unlist(lapply(blocks,`[[`,'point_id'))))
map<-integer(11153745L);map[wanted]<-seq_along(wanted)
features<-matrix(NA_real_,length(wanted),12)
model<-cloudweaver_load_model('E:/lidar_temp/cloudweaverR-work/wui-geometry12-100/checkpoints/best.pt','cuda')
reader<-cloudweaverR:::pointnext_las_reader(file.path(root,'fresh-features.las'),model$config$feature_schema$names)
repeat {b<-reader(32768L);if(is.null(b))break;at<-map[b$id];take<-which(at>0L);if(length(take))features[at[take],]<-b$features[take,,drop=FALSE]}
stopifnot(all(is.finite(features)));max_delta<-0;changed<-0;n<-0
batch<-getFromNamespace('.predict_batch','cloudweaverR')
for(start in seq(1,length(blocks),8L)){
 q<-blocks[start:min(start+7L,length(blocks))]
 a<-batch(model,lapply(q,function(b)list(xyz=b$xyz,features=b$features)))
 b<-batch(model,lapply(q,function(b)list(xyz=b$xyz,features=features[map[b$point_id],,drop=FALSE])))
 for(j in seq_along(q)){take<-q[[j]]$supervise;max_delta<-max(max_delta,max(abs(a[[j]]-b[[j]])));changed<-changed+sum(max.col(a[[j]],ties.method='first')[take]!=max.col(b[[j]],ties.method='first')[take]);n<-n+sum(take)}
}
report<-list(supervised_points=n,changed_labels=changed,max_probability_difference=max_delta)
jsonlite::write_json(report,file.path(root,'storage-replay.json'),auto_unbox=TRUE,pretty=TRUE,digits=12);print(report)
