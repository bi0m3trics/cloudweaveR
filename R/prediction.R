.predict_batch <- function(model,crops) {
 sizes<-vapply(crops,function(x)nrow(x$xyz),integer(1));N<-max(256L,sizes);B<-length(crops);C<-model$config$in_channels
 if(any(sizes<1))stop('empty crop')
 x<-array(0,c(B,N,3));f<-array(0,c(B,C,N));schema<-model$config$feature_schema
 for(i in seq_len(B)) {
  xyz<-as.matrix(crops[[i]]$xyz);features<-as.matrix(crops[[i]]$features)
  if(ncol(xyz)!=3||nrow(features)!=sizes[i]||ncol(features)!=C||any(!is.finite(xyz))||any(!is.finite(features)))stop('invalid prediction input')
  if(!isTRUE(crops[[i]]$centered))xyz<-sweep(xyz,2,colMeans(xyz))
  if(length(schema$coordinate_channels))features[,schema$coordinate_channels]<-xyz
  features<-sweep(sweep(features,2,schema$center),2,schema$scale,'/')
  ix<-c(seq_len(sizes[i]),rep(1L,N-sizes[i]));x[i,,]<-xyz[ix,,drop=FALSE];f[i,,]<-t(features[ix,,drop=FALSE])
 }
 model$eval()
 .predict_packed_batch(model,x,f,sizes)
}
.predict_packed_batch <- function(model,x,f,sizes) {
 dev<-model$parameters[[1]]$device
 p<-torch::with_no_grad({as.array(model(torch::torch_tensor(x,dtype=torch::torch_float(),device=dev),torch::torch_tensor(f,dtype=torch::torch_float(),device=dev))$softmax(dim=2)$permute(c(1,3,2))$cpu())})
 lapply(seq_along(sizes),function(i)matrix(p[i,seq_len(sizes[i]),,drop=FALSE],nrow=sizes[i],ncol=length(model$config$classes)))
}
predict_pointnext <- function(model,xyz,features,probabilities=TRUE) {
 p<-.predict_batch(model,list(list(xyz=as.matrix(xyz),features=as.matrix(features))))[[1]];j<-max.col(p,ties.method='first')
 out<-list(label=model$config$classes[j],confidence=p[cbind(seq_len(nrow(p)),j)])
 if(probabilities)out$probabilities<-p
 out
}
.predict_forest_knn <- function(model,las,point_budget=16384L,grid_step=2,batch_size=1L,coordinates=NULL) {
 schema<-model$config$feature_schema;k<-length(model$config$classes);n<-nrow(las@data)
 if(point_budget<256L||point_budget!=as.integer(point_budget)||batch_size<1L||batch_size!=as.integer(batch_size)||!is.finite(grid_step)||grid_step<=0)stop('Invalid cloudweaveR prediction geometry')
 if(!'hag'%in%names(las@data))stop('cloudweaveR prediction requires height above ground')
 if(!all(schema$names%in%names(las@data)))stop('cloudweaveR prediction feature schema is incomplete')
 # cloudweaveR defines both model position and the first three feature channels in
 # localized X/Y/HAG space.  Physical elevation Z remains only in the LAS.
 xyz<-coordinates
 if(is.null(xyz)) {
  xyz<-cbind(las@data$X,las@data$Y,las@data$hag)
  xyz<-sweep(xyz,2,apply(xyz,2,min),'-')
 }
 if(!identical(dim(xyz),c(n,3L))||any(!is.finite(xyz)))stop('Invalid cloudweaveR model coordinates')
 index<-.Call('pn_forest_knn_index',xyz,PACKAGE='cloudweaveR')
 xyz<-.Call('pn_forest_knn_coordinates',index,PACKAGE='cloudweaveR')
 centers<-.Call('pn_cloudweaver_prediction_centers',index,as.double(grid_step),PACKAGE='cloudweaveR')
 accumulator<-.Call('pn_cloudweaver_acc_init',as.double(n),as.integer(k),PACKAGE='cloudweaveR')
 features<-as.matrix(las@data[,schema$names,with=FALSE])
 if(ncol(features)!=model$config$in_channels || any(!is.finite(features)))stop('Invalid forest features')
 model$eval()
 indices<-list();processed<-0L
 flush<-function() {
  if(!length(indices))return(invisible(NULL))
  packed<-.Call('pn_pack_forest_crops',xyz,features,indices,as.integer(schema$coordinate_channels),
                schema$center,schema$scale,PACKAGE='cloudweaveR')
  probabilities<-.predict_packed_batch(model,packed$x,packed$f,lengths(indices))
  for(i in seq_along(indices)).Call('pn_cloudweaver_acc_add',accumulator,indices[[i]],probabilities[[i]],PACKAGE='cloudweaveR')
  processed<<-processed+length(indices);indices<<-list()
  if(processed%%100L<batch_size)message('cloudweaveR KNN prediction: ',processed,' / ',length(centers),' crops')
  invisible(NULL)
 }
 add_crop<-function(center) {
  ids<-.Call('pn_forest_knn_query',index,as.integer(center),as.integer(point_budget),PACKAGE='cloudweaveR')
  if(length(ids)<point_budget)ids<-c(ids,rep(ids,length.out=point_budget-length(ids)))
  indices[[length(indices)+1L]]<<-ids
  if(length(indices)>=batch_size)flush()
  invisible(NULL)
 }
 for(center in centers)add_crop(center)
 flush()
 # Match cloudweaveR's direct-coverage guarantee without nearest-neighbor label
 # propagation.  In normal runs the regular grid already covers every voxel.
 repeat {
  uncovered<-.Call('pn_cloudweaver_acc_uncovered',accumulator,PACKAGE='cloudweaveR')
  if(is.null(uncovered))break
  add_crop(uncovered);flush()
 }
 result<-.Call('pn_cloudweaver_acc_finish',accumulator,as.integer(match(4L,model$config$classes)-1L),PACKAGE='cloudweaveR')
 result$label<-model$config$classes[result$label+1L]
 result$crops<-processed;result$grid_centers<-length(centers);result
}
.model_signature <- function(model) digest::digest(list(model$config,lapply(model$state_dict(),function(x)as.array(x$cpu()))),algo='sha256')
.write_records <- function(path,x) {con<-file(path,'ab');on.exit(close(con));writeBin(as.double(t(x)),con,size=8,endian='little')}
.read_records <- function(con,rows,cols) {v<-readBin(con,'double',n=as.integer(rows*cols),size=8,endian='little');if(length(v)%%cols)stop('truncated spool');matrix(v,ncol=cols,byrow=TRUE)}
.atomic_rds <- function(x,path){saveRDS(x,paste0(path,'.tmp'));if(!file.rename(paste0(path,'.tmp'),path))stop('manifest commit failed')}
predict_pointnext_stream <- function(model,reader,output_dir,source_id,tile_size=20,halo=2,point_budget=4096L,overlap=.25,read_points=65536L,memory_budget_mb=512,probabilities=FALSE,weighting=c('uniform','center'),batch_size=1L,crop_contract=NULL,spatial_votes=1L,spatial_engine=c("batched","reference"),reference_batch_size=2L) {
 clock<-function().Call('pn_clock',PACKAGE='cloudweaveR');started<-clock();timing<-list()
 spatial_engine<-match.arg(spatial_engine)
 if(length(reference_batch_size)!=1L||!is.finite(reference_batch_size)||reference_batch_size<1||reference_batch_size!=as.integer(reference_batch_size))stop('reference_batch_size must be a positive integer')
 weighting<-match.arg(weighting);k<-length(model$config$classes);f<-model$config$in_channels
 if(is.null(crop_contract))crop_contract<-model$config$crop_contract
 spatial<-!is.null(crop_contract)
 if(spatial) {
  crop_contract<-.core_contract(crop_contract,point_budget)
  if(!is.null(model$config$crop_point_budget)&&point_budget!=model$config$crop_point_budget)stop('prediction point budget differs from training')
  if(!is.null(model$config$crop_contract)&&!identical(crop_contract,model$config$crop_contract))stop('prediction/training crop contract mismatch')
  if(weighting!='uniform'||length(spatial_votes)!=1||!is.finite(spatial_votes)||spatial_votes<1||spatial_votes!=as.integer(spatial_votes))stop('core/context prediction requires uniform weighting and positive integer spatial_votes')
  tile_size<-crop_contract$core_size;halo<-0
  had_seed<-exists('.Random.seed',.GlobalEnv);saved_seed<-if(had_seed)get('.Random.seed',.GlobalEnv)else NULL
  on.exit({if(had_seed)assign('.Random.seed',saved_seed,.GlobalEnv)else if(exists('.Random.seed',.GlobalEnv))rm('.Random.seed',envir=.GlobalEnv)},add=TRUE)
 }
 if(tile_size<=0||halo<0||halo>tile_size||point_budget<256||read_points<1||overlap<0||overlap>=1||batch_size<1L)stop('invalid tiling options')
 # Includes R copies, halo replication and output buffers; model/tensor memory is additional.
 estimate<-8*(read_points*(f+4)*32+batch_size*point_budget*(f+k+8)*8)/1024^2
 if(spatial)estimate<-estimate+8*crop_contract$context_pool_size*(f+4)*2/1024^2
 if(length(memory_budget_mb)!=1L||!is.finite(memory_budget_mb)||memory_budget_mb<=0)stop('memory_budget_mb must be finite and positive')
 if(estimate>memory_budget_mb)stop(sprintf('chunk working-memory estimate %.1f MiB exceeds budget; reduce read_points/point_budget',estimate))
 dir.create(output_dir,recursive=TRUE,showWarnings=FALSE)
 cfg<-list(version=1L,source_id=source_id,model=.model_signature(model),tile_size=tile_size,halo=halo,point_budget=point_budget,overlap=overlap,read_points=read_points,probabilities=probabilities,weighting=weighting,batch_size=batch_size)
 if(spatial){cfg$crop_contract<-crop_contract;cfg$spatial_votes<-spatial_votes}
 if(spatial&&spatial_engine=='batched'){cfg$version<-2L;cfg$spatial_engine<-'batched-v2';cfg$reference_batch_size<-reference_batch_size}
 config_path<-file.path(output_dir,'config.rds')
 if(file.exists(config_path)){if(!identical(readRDS(config_path),cfg))stop('Prediction run configuration/source/model mismatch')}else{
  if(length(list.files(output_dir,all.files=FALSE)))stop('output_dir must be empty for a new run')
  .atomic_rds(cfg,config_path)
 }
 manifest_path<-file.path(output_dir,'manifest.rds')
 if(!file.exists(manifest_path)) {
  # Incomplete preprocessing is safely rebuilt; completed tile prediction files are only created after the manifest.
  stale<-list.files(output_dir,pattern='^spool_.*[.]bin$',full.names=TRUE);if(length(stale))unlink(stale)
  total<-0;tiles<-character()
  repeat {
   block<-reader(read_points);if(is.null(block))break
   xyz<-as.matrix(block$xyz);features<-as.matrix(block$features);ids<-as.double(block$id);n<-nrow(xyz)
   if(n>read_points||n<1||ncol(xyz)!=3||ncol(features)!=f||nrow(features)!=n||!identical(ids,as.double(total+seq_len(n)))||any(!is.finite(xyz))||any(!is.finite(features)))stop('reader must return finite chunks <=read_points with sequential original IDs')
   tx<-floor(xyz[,1]/tile_size);ty<-floor(xyz[,2]/tile_size);records<-cbind(ids,xyz,features)
   for(dx in -1:1)for(dy in -1:1) {
    xx<-tx+dx;yy<-ty+dy
    keep<-xyz[,1]>=xx*tile_size-halo & xyz[,1]<(xx+1)*tile_size+halo & xyz[,2]>=yy*tile_size-halo & xyz[,2]<(yy+1)*tile_size+halo
    if(!any(keep))next
    keys<-paste0(format(xx[keep],scientific=FALSE,trim=TRUE),'_',format(yy[keep],scientific=FALSE,trim=TRUE))
    groups<-split(which(keep),keys)
    for(key in names(groups)) {name<-paste0('spool_',key,'.bin');.write_records(file.path(output_dir,name),records[groups[[key]],,drop=FALSE]);tiles<-union(tiles,name)}
   }
   total<-total+n
  }
  if(total==0)stop('source contains no points')
  manifest<-list(total=total,tiles=sort(tiles),classes=model$config$classes,feature_schema=model$config$feature_schema,working_memory_estimate_mb=estimate)
  .atomic_rds(manifest,manifest_path)
 }else manifest<-readRDS(manifest_path)
 timing$preprocessing_seconds<-clock()-started;phase<-clock()
 if(spatial&&spatial_engine=='batched') {
  timing$execution<-.predict_spatial_tiles(model,manifest,output_dir,point_budget,batch_size,crop_contract,spatial_votes,max(0,memory_budget_mb-estimate),reference_batch_size=reference_batch_size)
 }else for(tile in manifest$tiles) {
  dest<-file.path(output_dir,sub('spool_','prediction_',tile,fixed=TRUE));if(file.exists(dest))next
  tmp<-paste0(dest,'.tmp');if(file.exists(tmp))unlink(tmp)
  input<-file(file.path(output_dir,tile),'rb');previous<-NULL;queue<-list()
  flush<-function() {
   if(!length(queue))return(invisible(NULL))
   probs<-.predict_batch(model,lapply(queue,function(x)list(xyz=x$rows[,2:4,drop=FALSE],features=x$rows[,-(1:4),drop=FALSE])))
   for(j in seq_along(queue)) {
    take<-queue[[j]]$supervise;if(is.null(take))take<-rep(TRUE,nrow(queue[[j]]$rows))
    .write_records(tmp,cbind(queue[[j]]$rows[take,1],probs[[j]][take,,drop=FALSE],queue[[j]]$weight[take]))
   }
   queue<<-list()
  }
  if(spatial) {
   cell<-as.numeric(strsplit(sub('[.]bin$','',sub('^spool_','',tile)),'_',fixed=TRUE)[[1]])
   center<-(cell+.5)*tile_size;radius<-crop_contract$crop_radius
   bounds<-expand.grid(x=seq(floor((center[1]-radius)/tile_size),floor((center[1]+radius)/tile_size)),y=seq(floor((center[2]-radius)/tile_size),floor((center[2]+radius)/tile_size)))
   names<-paste0('spool_',format(bounds$x,scientific=FALSE,trim=TRUE),'_',format(bounds$y,scientific=FALSE,trim=TRUE),'.bin');names<-sort(setdiff(intersect(names,manifest$tiles),tile))
   seed<-as.integer((crop_contract$seed+strtoi(substr(digest::digest(tile,algo='sha256'),1,7),16))%%2147483647)
   set.seed(seed)
   context<-.Call('pn_spatial_context',file.path(output_dir,names),as.double(center),as.double(radius),as.integer(crop_contract$context_pool_size),as.integer(f+4L),as.double(seed),PACKAGE='cloudweaveR')
   if(!nrow(context))context<-.Call('pn_spatial_context',file.path(output_dir,tile),as.double(center),as.double(radius),as.integer(crop_contract$context_pool_size),as.integer(f+4L),as.double(seed),PACKAGE='cloudweaveR')
   for(vote in seq_len(spatial_votes)) {
    seek(input,0,'start')
    repeat {
     core<-.read_records(input,crop_contract$core_budget,f+4L);if(!nrow(core))break
     crop<-.core_context_rows(core,context,point_budget,crop_contract$context_cell_size)
     queue[[length(queue)+1L]]<-list(rows=crop$rows,weight=rep(1,point_budget),supervise=crop$supervise)
     if(length(queue)>=batch_size)flush()
    }
   }
  }else repeat {
   take<-point_budget-if(is.null(previous))0L else nrow(previous)
   new<-.read_records(input,take,f+4L);if(!nrow(new))break
   rows<-rbind(previous,new);n<-nrow(rows)
   weight<-rep(1,n)
   if(weighting=='center') {
    local<-sweep(rows[,2:3,drop=FALSE],2,colMeans(rows[,2:3,drop=FALSE]));weight<-pmax(.05,1-sqrt(rowSums(local^2))/(sqrt(2)*(tile_size/2+halo)))
   }
   queue[[length(queue)+1L]]<-list(rows=rows,weight=weight)
   if(length(queue)>=batch_size)flush()
   keep<-min(n-1L,as.integer(point_budget*overlap));previous<-if(keep>0)tail(rows,keep)else NULL
  }
  flush();close(input)
  if(!file.rename(tmp,dest))stop('tile commit failed')
 }
 timing$prediction_seconds<-clock()-phase;phase<-clock()
 # Reduction always restarts from zero: committed tile contributions are never double-counted after a crash.
 acc<-file.path(output_dir,'accumulator.bin');.Call('pn_acc_init',acc,as.double(manifest$total),as.integer(k),PACKAGE='cloudweaveR')
 for(tile in manifest$tiles) {
  con<-file(file.path(output_dir,sub('spool_','prediction_',tile,fixed=TRUE)),'rb')
  repeat{rows<-.read_records(con,read_points,k+2L);if(!nrow(rows))break;.Call('pn_acc_add',acc,as.double(rows[,1]),rows[,2:(k+1),drop=FALSE],as.double(rows[,k+2]),as.double(manifest$total),PACKAGE='cloudweaveR')}
  close(con)
 }
 timing$reduction_seconds<-clock()-phase;phase<-clock()
 output<-file.path(output_dir,'predictions.csv');tmp<-paste0(output,'.tmp');con<-file(tmp,'wt');written<-FALSE;min_coverage<-Inf
 for(start in seq(0,manifest$total-1,by=read_points)) {
  n<-as.integer(min(read_points,manifest$total-start));rows<-.Call('pn_acc_read',acc,as.double(start),n,as.integer(k),PACKAGE='cloudweaveR')
  if(any(rows[,k+1]<=0)||any(rows[,k+2]<1)){close(con);stop('coverage failure: eligible points missing predictions')}
  p<-rows[,seq_len(k),drop=FALSE]/rows[,k+1];j<-max.col(p,ties.method='first');min_coverage<-min(min_coverage,rows[,k+2])
  out<-data.frame(source_id=source_id,point_id=format(start+seq_len(n),scientific=FALSE,trim=TRUE),label=model$config$classes[j],confidence=p[cbind(seq_len(n),j)],coverage=rows[,k+2])
  if(probabilities){colnames(p)<-paste0('probability_',seq_len(k));out<-cbind(out,p)}
  utils::write.table(out,con,sep=',',row.names=FALSE,col.names=!written,append=written,quote=TRUE);written<-TRUE
 }
 close(con);if(file.exists(output))unlink(output);if(!file.rename(tmp,output))stop('output commit failed')
 timing$output_seconds<-clock()-phase
 report<-list(timing=timing,points=manifest$total,min_coverage=min_coverage,output=normalizePath(output,winslash='/'),working_memory_estimate_mb=estimate,classes=model$config$classes)
 .atomic_rds(report,file.path(output_dir,'complete.rds'));invisible(report)
}
pointnext_las_reader <- function(path,feature_names) {
 info<-.Call('pn_las_info',normalizePath(path,winslash='/'),PACKAGE='cloudweaveR');offset<-0
 function(n) {
  if(offset>=info$count)return(NULL)
  b<-.Call('pn_las_read',normalizePath(path,winslash='/'),as.double(offset),as.integer(n),PACKAGE='cloudweaveR');offset<<-offset+nrow(b$xyz)
  b$attributes$X<-b$xyz[,1];b$attributes$Y<-b$xyz[,2];b$attributes$Z<-b$xyz[,3]
  if(!all(feature_names%in%names(b$attributes)))stop('LAS feature schema unavailable: ',paste(setdiff(feature_names,names(b$attributes)),collapse=', '))
  b$features<-as.matrix(b$attributes[,feature_names,drop=FALSE]);b
 }
}
predict_pointnext_las <- function(model,path,output_dir,...) {
 if(!file.exists(path))stop('LAS/LAZ file not found')
 source_id<-digest::digest(file=path,algo='sha256');input<-path
 if(grepl('[.]laz$',path,ignore.case=TRUE)) {
  if(!requireNamespace('rlas',quietly=TRUE))stop('Install rlas for LAZ streaming decompression')
  dir.create(output_dir,recursive=TRUE,showWarnings=FALSE)
  # Decompression is disk-streamed by LASlib, never materialized as an R data frame.
  input<-file.path(dirname(normalizePath(output_dir,winslash='/')),paste0('.pointnext-',source_id,'.las'))
  if(!file.exists(input)){tmp<-sub('[.]las$','.tmp.las',input);rlas::read_and_write.las(path,tmp,filter='-keep_every_nth 1');if(!file.rename(tmp,input))stop('LAZ decompression commit failed')}
 }
 reader<-pointnext_las_reader(input,model$config$feature_schema$names)
 predict_pointnext_stream(model,reader,output_dir,source_id,...)
}
