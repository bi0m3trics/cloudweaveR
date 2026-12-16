# Spatial inference keeps the original crop sequence and RNG contract. Only
# execution is batched across tiles. The reference engine remains available.
.spatial_pack <- function(queue,schema) {
 rows<-lapply(queue,`[[`,'rows')
 centers<-t(vapply(rows,function(r)colMeans(r[,2:4,drop=FALSE]),numeric(3)))
 .Call('pn_spatial_pack',rows,centers,schema,PACKAGE='cloudweaveR')
}
.spatial_submit <- function(model,packed) {
 dev<-model$parameters[[1]]$device
 torch::with_no_grad({model(torch::torch_tensor(packed$xyz,dtype=torch::torch_float(),device=dev),
                     torch::torch_tensor(packed$features,dtype=torch::torch_float(),device=dev))$softmax(dim=2)$permute(c(1,3,2))})
}
.predict_spatial_tiles <- function(model,manifest,output_dir,point_budget,batch_size,
                                   contract,votes,cache_mb,tiles=manifest$tiles,
                                   pipeline=TRUE,reference_batch_size=2L) {
 clock<-function().Call('pn_clock',PACKAGE='cloudweaveR')
 if(length(reference_batch_size)!=1L||!is.finite(reference_batch_size)||reference_batch_size<1||reference_batch_size!=as.integer(reference_batch_size))stop('invalid reference batch size')
 started<-clock();f<-model$config$in_channels;tile_size<-contract$core_size
 cache<-.Call('pn_spatial_cache_create',as.integer(f+4L),as.double(cache_mb*1024^2),PACKAGE='cloudweaveR')
 # Hash membership replaces repeated scans of the entire tile-name vector.
 membership<-list2env(stats::setNames(rep(list(TRUE),length(manifest$tiles)),manifest$tiles),hash=TRUE,parent=emptyenv())
 metrics<-list(crops=0L,batches=0L,tiles=0L,prepare_seconds=0,pack_seconds=0,
               submit_seconds=0,collect_seconds=0,write_seconds=0,max_batch=0L,singleton_batches=0L)
 queue<-list();pending<-NULL;model$eval()
 commit<-function(state) {
  if(state$sealed&&state$remaining==0L&&!state$committed) {
   if(!file.rename(state$tmp,state$dest))stop('tile commit failed')
   state$committed<-TRUE;metrics$tiles<<-metrics$tiles+1L
   if(metrics$tiles%%500L==0L)message('Spatial prediction: ',metrics$tiles,' / ',length(tiles),' tiles')
  }
 }
 collect<-function() {
  if(is.null(pending))return(invisible(NULL))
  t<-clock();p<-as.array(pending$probabilities$cpu());metrics$collect_seconds<<-metrics$collect_seconds+clock()-t
  q<-pending$queue;t<-clock()
  .Call('pn_spatial_write_at',vapply(q,function(x)x$state$tmp,character(1)),
        lapply(q,`[[`,'rows'),lapply(q,`[[`,'supervise'),p,vapply(q,`[[`,numeric(1),'offset'),PACKAGE='cloudweaveR')
  for(crop in q){crop$state$remaining<-crop$state$remaining-1L;commit(crop$state)}
  metrics$write_seconds<<-metrics$write_seconds+clock()-t;pending<<-NULL
  invisible(NULL)
 }
 submit<-function(batch) {
  if(!length(batch))return(invisible(NULL))
  # Pack the next batch while the previously submitted CUDA work can execute.
  # R stays on its main thread; one pending result bounds tensor/host memory.
  t<-clock();packed<-.spatial_pack(batch,model$config$feature_schema);metrics$pack_seconds<<-metrics$pack_seconds+clock()-t
  collect();t<-clock();p<-.spatial_submit(model,packed);metrics$submit_seconds<<-metrics$submit_seconds+clock()-t
  pending<<-list(probabilities=p,queue=batch)
  metrics$crops<<-metrics$crops+length(batch);metrics$batches<<-metrics$batches+1L
  metrics$max_batch<<-max(metrics$max_batch,length(batch))
  if(length(batch)==1L)metrics$singleton_batches<<-metrics$singleton_batches+1L
  if(!pipeline)collect()
  invisible(NULL)
 }
 flush<-function(){if(length(queue)){submit(queue);queue<<-list()};invisible(NULL)}
 for(tile in tiles) {
  dest<-file.path(output_dir,sub('spool_','prediction_',tile,fixed=TRUE));if(file.exists(dest))next
  state<-new.env(parent=emptyenv());state$dest<-dest;state$tmp<-paste0(dest,'.tmp')
  state$remaining<-0L;state$sealed<-FALSE;state$committed<-FALSE
  if(file.exists(state$tmp))unlink(state$tmp)
  if(!file.create(state$tmp))stop('cannot create tile transaction')
  core_rows<-file.info(file.path(output_dir,tile))$size/((f+4L)*8)
  tile_crops<-ceiling(core_rows/contract$core_budget)*votes;crop_number<-0L
  t<-clock()
  cell<-as.numeric(strsplit(sub('[.]bin$','',sub('^spool_','',tile)),'_',fixed=TRUE)[[1]])
  center<-(cell+.5)*tile_size;radius<-contract$crop_radius
  bounds<-expand.grid(x=seq(floor((center[1]-radius)/tile_size),floor((center[1]+radius)/tile_size)),y=seq(floor((center[2]-radius)/tile_size),floor((center[2]+radius)/tile_size)))
  neighbors<-paste0('spool_',format(bounds$x,scientific=FALSE,trim=TRUE),'_',format(bounds$y,scientific=FALSE,trim=TRUE),'.bin')
  present<-vapply(neighbors,exists,logical(1),envir=membership,inherits=FALSE)
  neighbors<-sort(neighbors[present&neighbors!=tile])
  seed<-as.integer((contract$seed+strtoi(substr(digest::digest(tile,algo='sha256'),1,7),16))%%2147483647)
  set.seed(seed)
  context<-.Call('pn_spatial_context_cached',cache,file.path(output_dir,neighbors),as.double(center),as.double(radius),as.integer(contract$context_pool_size),as.double(seed),PACKAGE='cloudweaveR')
  if(!nrow(context))context<-.Call('pn_spatial_context_cached',cache,file.path(output_dir,tile),as.double(center),as.double(radius),as.integer(contract$context_pool_size),as.double(seed),PACKAGE='cloudweaveR')
  probability<-NULL
  if(!is.null(contract$context_cell_size)) {
   grid<-cloudweaver_voxel_sample(context[,2:4,drop=FALSE],contract$context_cell_size)
   probability<-1/grid$counts[grid$map]
  }
  metrics$prepare_seconds<-metrics$prepare_seconds+clock()-t
  for(vote in seq_len(votes)) {
   offset<-0
   repeat {
    t<-clock();core<-.Call('pn_spatial_cache_rows',cache,file.path(output_dir,tile),as.double(offset),as.integer(contract$core_budget),PACKAGE='cloudweaveR')
    if(!nrow(core)){metrics$prepare_seconds<-metrics$prepare_seconds+clock()-t;break}
    contribution_offset<-(vote-1)*core_rows+offset
    offset<-offset+nrow(core);crop_number<-crop_number+1L
    crop<-.core_context_rows(core,context,point_budget,context_probability=probability)
    metrics$prepare_seconds<-metrics$prepare_seconds+clock()-t
    state$remaining<-state$remaining+1L
    entry<-list(rows=crop$rows,supervise=crop$supervise,state=state,offset=as.double(contribution_offset))
    # Preserve legacy singleton arithmetic; full crops still batch across tiles.
    singleton<-reference_batch_size==1L || (crop_number==tile_crops && tile_crops%%reference_batch_size==1L)
    if(singleton)submit(list(entry))else {queue[[length(queue)+1L]]<-entry;if(length(queue)>=batch_size)flush()}
   }
  }
  state$sealed<-TRUE;commit(state)
 }
 flush();collect()
 metrics$elapsed_seconds<-clock()-started
 metrics$mean_batch<-if(metrics$batches)metrics$crops/metrics$batches else 0
 metrics$cache<-.Call('pn_spatial_cache_stats',cache,PACKAGE='cloudweaveR')
 metrics$pipeline<-pipeline;metrics$reference_batch_size<-reference_batch_size;metrics
}
