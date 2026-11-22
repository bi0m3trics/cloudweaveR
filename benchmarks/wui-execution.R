# Arguments: released installation, candidate R library, baseline prediction
# directory, new benchmark directory, mode (pilot or full), repository path.
args<-commandArgs(TRUE);stopifnot(length(args)==6)
base<-args[1];candidate<-args[2];baseline<-args[3];root<-args[4];mode<-args[5];repo<-args[6]
.libPaths(c(candidate,file.path(base,'library'),.libPaths()))
Sys.setenv(R_LIBS=paste(.libPaths(),collapse=.Platform$path.sep),TORCH_HOME=file.path(base,'torch-runtime'),POINTNEXT_NATIVE_DLL=file.path(base,'library/cloudweaverR/native/win-x64/pointnext_native.dll'),OMP_NUM_THREADS=8,MKL_NUM_THREADS=8,OPENBLAS_NUM_THREADS=8)
library(cloudweaverR);library(torch);torch_set_num_threads(8L);ns<-asNamespace('cloudweaverR')
model<-cloudweaver_load_model(file.path(base,'models/wui_als/best.pt'),device='cuda')
manifest<-readRDS(file.path(baseline,'manifest.rds'));config<-readRDS(file.path(baseline,'config.rds'))
stopifnot(identical(get('.model_signature',ns)(model),config$model))
dir.create(root,recursive=TRUE,showWarnings=FALSE)
read_records<-get('.read_records',ns)
read_tile<-function(path){con<-file(path,'rb');on.exit(close(con));read_records(con,as.integer(file.info(path)$size/80),10L)}
compare<-function(dir,tiles) {
 total<-0;changed<-0;max_delta<-0;sum_delta<-0;max_record_delta<-0;max_changed_margin<-0
 for(tile in tiles) {
  name<-sub('spool_','prediction_',tile,fixed=TRUE)
  a<-read_tile(file.path(baseline,name));b<-read_tile(file.path(dir,name))
  stopifnot(identical(a[,c(1,10)],b[,c(1,10)]))
  max_record_delta<-max(max_record_delta,max(abs(a[,2:9]-b[,2:9])))
  pa<-rowsum(a[,2:9],a[,1],reorder=FALSE)/config$spatial_votes
  pb<-rowsum(b[,2:9],b[,1],reorder=FALSE)/config$spatial_votes
  la<-max.col(pa,ties.method='first');lb<-max.col(pb,ties.method='first');different<-la!=lb
  delta<-abs(pa[cbind(seq_len(nrow(pa)),la)]-pb[cbind(seq_len(nrow(pb)),lb)])
  if(any(different)){ordered<-t(apply(pa[different,,drop=FALSE],1,sort,decreasing=TRUE));max_changed_margin<-max(max_changed_margin,max(ordered[,1]-ordered[,2]))}
  total<-total+nrow(pa);changed<-changed+sum(different);max_delta<-max(max_delta,max(delta));sum_delta<-sum_delta+sum(delta)
 }
 list(points=total,changed_labels=changed,label_agreement=1-changed/total,max_confidence_delta=max_delta,mean_confidence_delta=sum_delta/total,max_vote_probability_delta=max_record_delta,max_changed_label_margin=max_changed_margin)
}
prepare<-function(name) {
 dir<-file.path(root,name);dir.create(dir,recursive=TRUE,showWarnings=FALSE)
 stopifnot(!length(list.files(dir,pattern='^prediction_')))
 targets<-file.path(dir,manifest$tiles);missing<-!file.exists(targets)
 if(any(missing))stopifnot(all(file.link(file.path(baseline,manifest$tiles[missing]),targets[missing])))
 dir
}
if(mode%in%c('pilot','pilot8')) {
 # Four contiguous windows cover different densities while retaining locality.
 starts<-as.integer(seq(1,length(manifest$tiles)-127,length.out=4));tiles<-manifest$tiles[unlist(lapply(starts,function(i)i+0:127))]
}else {stopifnot(mode=='full');tiles<-manifest$tiles}
# A warm-up is outside every measured interval.
warm<-matrix(0,4096,3);feat<-matrix(0,4096,13);invisible(cloudweaverR:::predict_pointnext(model,warm,feat));cuda_synchronize()
results<-if(mode=='pilot8')jsonlite::read_json(file.path(root,'results.json'),simplifyVector=FALSE)else list()
if(mode=='pilot') {
 # Extract the unchanged production reference tile loop; no alternate crop implementation.
 lines<-readLines(file.path(repo,'R/prediction.R'));start<-grep('}else for(tile in manifest$tiles)',lines,fixed=TRUE);end<-grep(' timing$prediction_seconds<-',lines,fixed=TRUE)
 body<-lines[start:(end-1)];body[1]<-' for(tile in manifest$tiles) {'
 text<-paste(c('function(model,manifest,output_dir,point_budget,batch_size,crop_contract,spatial_votes) {',
   'f<-model$config$in_channels;spatial<-TRUE;tile_size<-crop_contract$core_size',body,'}'),collapse='\n')
 # Context lookup must use every source tile, even for a selected output window.
 # The reference loop reads manifest$tiles for both context and iteration.
 # Keep the full manifest and narrow only the outer iteration in its source.
 text<-sub('for(tile in manifest$tiles)', 'for(tile in selected_tiles)', text,fixed=TRUE)
 env<-new.env(parent=ns);env$selected_tiles<-tiles;reference<-eval(parse(text=text),envir=env)
 dir<-prepare('reference-b2');cuda_synchronize();t<-proc.time()[['elapsed']]
 reference(model,manifest,dir,4096L,2L,config$crop_contract,3L);cuda_synchronize()
 results$reference_b2<-list(elapsed_seconds=proc.time()[['elapsed']]-t,agreement=compare(dir,tiles))
 jsonlite::write_json(results,file.path(root,'results.json'),auto_unbox=TRUE,pretty=TRUE,digits=12)
}
for(batch in if(mode=='pilot')c(2L,8L)else 8L) {
 dir<-prepare(paste0('batched-b',batch))
 estimate<-8*(32768*(13+4)*32+batch*4096*(13+8+8)*8)/1024^2+8*16384*(13+4)*2/1024^2
 cuda_synchronize();metrics<-get('.predict_spatial_tiles',ns)(model,manifest,dir,4096L,batch,config$crop_contract,3L,256-estimate,tiles)
 cuda_synchronize();agreement<-compare(dir,tiles)
 results[[paste0('batched_b',batch)]]<-list(metrics=metrics,agreement=agreement)
 jsonlite::write_json(results,file.path(root,'results.json'),auto_unbox=TRUE,pretty=TRUE,digits=12)
 print(results[[paste0('batched_b',batch)]])
 # The initial strict gate is recorded, not silently relaxed after observing rounding.
 results[[paste0('batched_b',batch)]]$strict_agreement_gate<-agreement$max_confidence_delta<1e-4 && agreement$label_agreement>=.99999
 jsonlite::write_json(results,file.path(root,'results.json'),auto_unbox=TRUE,pretty=TRUE,digits=12)
 if(!results[[paste0('batched_b',batch)]]$strict_agreement_gate)warning('Strict numerical agreement gate not met; inspect label changes and margins.')
}
cat('Benchmark and agreement checks complete.\n')
