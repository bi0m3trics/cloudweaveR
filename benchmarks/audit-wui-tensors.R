base<-'C:/GitHubRepos/scansect_github/.codex-cloudweaver/arbor-work/offline-installation-0.3.1-final/0.3.1'
lib<-'C:/GitHubRepos/scansect_github/.codex-cloudweaver/arbor-work/wui-final-library'
.libPaths(c(lib,file.path(base,'library'),.libPaths()))
Sys.setenv(R_LIBS=paste(.libPaths(),collapse=.Platform$path.sep),TORCH_HOME=file.path(base,'torch-runtime'),POINTNEXT_NATIVE_DLL=file.path(lib,'cloudweaverR/native/win-x64/pointnext_native.dll'))
library(cloudweaverR);library(torch)
model<-cloudweaver_load_model('E:/lidar_temp/cloudweaverR-work/wui-geometry12-100/checkpoints/best.pt','cpu')
d<-readRDS('E:/lidar_temp/cloudweaverR-work/wui-geometry12-100/datasets.rds')$datasets$validation
paths<-d$blocks[d$sites=='5080_54435_new'];ns<-asNamespace('cloudweaverR')
max_x<-0;max_f<-0;targets<-0
for(path in paths) {
 b<-readRDS(path);ds<-pointnext_dataset(list(b),b$site,4096L,model$config$feature_schema)
 training<-get('.block',ns)(ds,1L,model,training=FALSE)
 rows<-cbind(b$point_id,b$xyz,b$features)
 deployment<-get('.spatial_pack',ns)(list(list(rows=rows)),model$config$feature_schema)
 x<-as.array(torch_tensor(deployment$xyz,dtype=torch_float()))
 f<-as.array(torch_tensor(deployment$features,dtype=torch_float()))
 max_x<-max(max_x,max(abs(as.array(training$x)-x)));max_f<-max(max_f,max(abs(as.array(training$f)-f)))
 expected<-match(b$labels,model$config$classes);expected[!b$supervise]<- -100L
 stopifnot(identical(as.integer(as.array(training$y)),as.integer(expected)))
 targets<-targets+sum(b$supervise)
}
report<-list(crops=length(paths),supervised_points=targets,position_tensor_max_difference=max_x,feature_tensor_max_difference=max_f,label_mapping_identical=TRUE,classes=model$config$classes,feature_schema=model$config$feature_schema,crop_contract=model$config$crop_contract)
stopifnot(max_x==0,max_f==0)
jsonlite::write_json(report,'E:/lidar_temp/cloudweaverR-work/wui-geometry12-raw-audit/tensor-parity.json',auto_unbox=TRUE,pretty=TRUE,digits=12)
cat('Validation and deployment tensors and label indices match exactly for all 64 crops.\n')
