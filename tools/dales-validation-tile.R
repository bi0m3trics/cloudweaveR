# One model per fresh R process: Rscript tools/dales-validation-tile.R historical|selected
library(cloudweaverR);library(torch)
args<-commandArgs(trailingOnly=TRUE);label<-if(length(args))args[1]else'selected'
if(!label%in%c('historical','selected'))stop('choose historical or selected')
work<-Sys.getenv('POINTNEXT_DALES_WORK','../dales-work');experiment<-file.path(work,'experiments-v1')
prepared<-readRDS(file.path(experiment,'crops','datasets.rds'));selected<-readRDS(file.path(experiment,'selection.rds'))
candidates<-prepared$config$source[prepared$config$source$partition=='validation',]
candidates$classes_present<-vapply(candidates$path,function(path){q<-readRDS(paste0(path,'.rds'))$qa$semantic_counts;sum(q[as.character(1:8)]>0)},integer(1))
candidates<-candidates[candidates$classes_present==max(candidates$classes_present),];tile<-candidates[which.min(candidates$points),]
parent<-file.path(experiment,'full-validation',tile$tile);dir.create(parent,recursive=TRUE,showWarnings=FALSE)
output<-file.path(parent,label);benchmark_path<-file.path(parent,paste0(label,'-benchmark.rds'));metrics_path<-file.path(parent,paste0(label,'-metrics.rds'))
checkpoint<-if(label=='historical')file.path(work,'model','best.pt')else selected$selected$checkpoint
source_hash<-digest::digest(file=tile$path,algo='sha256');checkpoint_hash<-digest::digest(file=checkpoint,algo='sha256')
if(file.exists(benchmark_path)&&file.exists(metrics_path)){
 previous<-readRDS(benchmark_path)
 stopifnot(identical(previous$checkpoint_sha256,checkpoint_hash),identical(previous$source_sha256,source_hash))
 cat('Completed full validation tile already exists:',label,'\n');quit(status=0)
}
cloudweaverR:::pointnext_native_load();torch_set_num_threads(4);model<-cloudweaverR:::load_pointnext(checkpoint,'cuda')
cached<-file.path(parent,paste0('.pointnext-',source_hash,'.las'))
# Prepare the same decompressed source for both model timings; report this separately.
decompression<-0
if(!file.exists(cached)){start<-proc.time()[['elapsed']];tmp<-paste0(cached,'.tmp.las');rlas::read_and_write.las(tile$path,tmp,filter='-keep_every_nth 1');stopifnot(file.rename(tmp,cached));decompression<-proc.time()[['elapsed']]-start}
block<-readRDS(prepared$datasets$validation$blocks[[1]]);invisible(cloudweaverR:::predict_pointnext(model,block$xyz,block$features));rm(block);gc();cuda_synchronize()
resumed<-file.exists(file.path(output,'config.rds'));start<-.Call('pn_clock',PACKAGE='cloudweaverR')
report<-cloudweaverR:::predict_pointnext_las(model,tile$path,output,tile_size=16,halo=3,point_budget=4096,overlap=.25,read_points=32768,memory_budget_mb=256,batch_size=2,spatial_votes=1)
cuda_synchronize();elapsed<-.Call('pn_clock',PACKAGE='cloudweaverR')-start
benchmark<-list(label=label,tile=tile,source_sha256=source_hash,checkpoint=checkpoint,checkpoint_sha256=checkpoint_hash,model_config=model$config,elapsed_seconds=elapsed,points_per_second=report$points/elapsed,host=.Call('pn_memory',PACKAGE='cloudweaverR'),gpu=cuda_memory_stats(),report=report,decompression_seconds=decompression,resumed=resumed,backend=cloudweaverR:::pointnext_backend_info())
saveRDS(benchmark,benchmark_path)
reader<-cloudweaverR:::pointnext_las_reader(cached,c('SemClass','PointID','hag','Anisotropy','Nx','Ny','Nz'))
con<-file(report$output,'rt');readLines(con,1);cm<-matrix(0,8,8);count<-0;hag_range<-c(Inf,-Inf)
repeat {
 lines<-readLines(con,32768);if(!length(lines))break
 pred<-utils::read.csv(text=paste(lines,collapse='\n'),header=FALSE,col.names=c('source_id','point_id','label','confidence','coverage'),colClasses=c('NULL','character','integer','numeric','numeric'))
 pred$point_id<-as.numeric(pred$point_id);truth<-reader(nrow(pred))
 stopifnot(nrow(truth$xyz)==nrow(pred),all(pred$point_id==truth$features[,'PointID']),all(pred$coverage>=1),all(pred$label%in%1:8),all(is.finite(pred$confidence)),all(pred$confidence>=0 & pred$confidence<=1),all(is.finite(truth$features)))
 normals<-sqrt(rowSums(truth$features[,c('Nx','Ny','Nz'),drop=FALSE]^2));stopifnot(all(normals<1e-6 | abs(normals-1)<1e-5))
 hag_range<-c(min(hag_range[1],truth$features[,'hag']),max(hag_range[2],truth$features[,'hag']))
 target<-truth$features[,'SemClass'];valid<-target%in%1:8;cm<-cm+matrix(tabulate((target[valid]-1)*8+pred$label[valid],nbins=64),8,8,byrow=TRUE);count<-count+nrow(pred)
}
close(con);stopifnot(count==tile$points,is.null(reader(1)),max(abs(hag_range-readRDS(paste0(tile$path,'.rds'))$qa$hag_range))<1e-4)
metrics<-getFromNamespace('.metrics_cm','cloudweaverR')(cm,1:8);saveRDS(metrics,metrics_path)
utils::write.csv(metrics$per_class,file.path(parent,paste0(label,'-classes.csv')),row.names=FALSE);utils::write.csv(metrics$confusion,file.path(parent,paste0(label,'-confusion.csv')))
print(metrics);print(benchmark[c('label','tile','elapsed_seconds','points_per_second','host','resumed')]);cat('Full validation tile IDs, stored predictors and complete coverage audited:',label,'\n')
