.core_contract <- function(contract,point_budget) {
 required<-c('version','mode','core_size','crop_radius','core_budget','context_pool_size','seed')
 if(!is.list(contract)||!all(required%in%names(contract))||contract$version!=1L||contract$mode!='core_context')stop('unsupported crop contract')
 nums<-unlist(contract[c('core_size','crop_radius','core_budget','context_pool_size','seed')])
 if(any(!is.finite(nums))||contract$core_size<=0||contract$crop_radius<=sqrt(2)*contract$core_size/2||contract$core_budget<1||contract$core_budget>=point_budget||contract$context_pool_size<point_budget||contract$seed<0)stop('invalid core/context geometry or budgets')
 if(!is.null(contract$context_cell_size)&&(length(contract$context_cell_size)!=1L||!is.finite(contract$context_cell_size)||contract$context_cell_size<=0))stop('Invalid context weighting cell size')
 contract
}
.core_context_rows <- function(core,context,point_budget,context_cell_size=NULL,context_probability=NULL) {
 n<-nrow(core);if(n<1||n>=point_budget)stop('invalid core target count')
 if(!nrow(context))context<-core
 probability<-context_probability
 if(is.null(probability)&&!is.null(context_cell_size)) {
  grid<-cloudweaver_voxel_sample(context[,2:4,drop=FALSE],context_cell_size)
  probability<-1/grid$counts[grid$map]
 }
 ix<-sample.int(nrow(context),point_budget-n,replace=nrow(context)<point_budget-n,prob=probability)
 rows<-rbind(core,context[ix,,drop=FALSE]);mask<-c(rep(TRUE,n),rep(FALSE,point_budget-n))
 shuffle<-sample.int(point_budget)
 list(rows=rows[shuffle,,drop=FALSE],supervise=mask[shuffle])
}
.instance_center <- function(label,pools,instances) {
 group<-instances[[as.character(label)]]
 if(length(group)){chosen<-group[[sample.int(length(group),1)]];return(chosen[sample.int(length(chosen),1)])}
 pool<-pools[[as.character(label)]];pool[sample.int(length(pool),1)]
}

.dales_read_feature_data <- function(path,columns,chunk=32768L,schema=NULL) {
 columns<-unique(columns)
 derived<-intersect(columns,c('Verticality','IntensityNormalized'))
 requested<-setdiff(columns,derived)
 if('Verticality'%in%derived)requested<-unique(c(requested,'Nz','NormalValid'))
 if('IntensityNormalized'%in%derived) {
  if(is.null(schema$intensity))stop('IntensityNormalized requires a saved intensity contract')
  requested<-unique(c(requested,schema$intensity$source))
 }
 if(!grepl('[.]las$',path,ignore.case=TRUE)) {
  d<-lidR::readLAS(path)@data
  if(!all(requested%in%names(d)))stop('feature columns missing: ',paste(setdiff(requested,names(d)),collapse=', '))
  if('Verticality'%in%derived)d$Verticality<-ifelse(d$NormalValid==1,1-abs(d$Nz),0)
  if('IntensityNormalized'%in%derived)d$IntensityNormalized<-as.numeric(cloudweaver_standardize_intensity(d[[schema$intensity$source]],schema$intensity))
  return(d)
 }
 # rlas 1.9.5's default selector omits extra dimensions beyond the ninth.
 # Read named scalar extras through our LAS parser, preserving exact row order.
 n<-.Call('pn_las_info',normalizePath(path,winslash='/'),PACKAGE='cloudweaverR')$count
 if(n<1||n>.Machine$integer.max)stop('Feature LAS exceeds the in-memory crop preparation limit')
 d<-data.table::as.data.table(stats::setNames(lapply(requested,function(x)numeric(n)),requested))
 for(start in seq(1,n,by=chunk)) {
  count<-as.integer(min(chunk,n-start+1));ids<-as.integer(start-1+seq_len(count))
  b<-.Call('pn_las_read',normalizePath(path,winslash='/'),as.double(start-1),count,PACKAGE='cloudweaverR')
  a<-b$attributes;a$X<-b$xyz[,1];a$Y<-b$xyz[,2];a$Z<-b$xyz[,3]
  if(!all(requested%in%names(a)))stop('feature columns missing: ',paste(setdiff(requested,names(a)),collapse=', '))
  if(!identical(b$id,as.double(ids)))stop('Feature reader original-row alignment failed')
  for(name in requested)data.table::set(d,i=ids,j=name,value=as.double(a[[name]]))
 }
 if('Verticality'%in%derived)data.table::set(d,j='Verticality',value=ifelse(d$NormalValid==1,1-abs(d$Nz),0))
 if('IntensityNormalized'%in%derived)data.table::set(d,j='IntensityNormalized',value=as.numeric(cloudweaver_standardize_intensity(d[[schema$intensity$source]],schema$intensity)))
 d
}

pointnext_prepare_dales_experiment <- function(feature_dir,output_dir,point_budget=4096L,core_size=8,crop_radius=8,core_budget=2048L,context_pool_size=16384L,banks=3L,crops_per_tile=64L,validation_crops_per_tile=64L,uniform_fraction=.5,seed=2026L,max_tile_points=2e7,feature_schema=NULL,context_cell_size=NULL) {
 if(!requireNamespace('lidR',quietly=TRUE))stop('lidR required')
 contract<-.core_contract(list(version=1L,mode='core_context',core_size=core_size,crop_radius=crop_radius,core_budget=as.integer(core_budget),context_pool_size=as.integer(context_pool_size),seed=seed),point_budget)
 if(!is.null(context_cell_size)){contract$context_cell_size<-context_cell_size;contract<-.core_contract(contract,point_budget)}
 if(banks<1||crops_per_tile<1||validation_crops_per_tile<1||uniform_fraction<0||uniform_fraction>1)stop('invalid sampling configuration')
 files<-readRDS(file.path(feature_dir,'manifest.rds'));files<-files[files$split=='train',,drop=FALSE]
 tiles<-sort(files$tile);set.seed(seed);validation_tiles<-sort(sample(tiles,max(1L,ceiling(length(tiles)*.2))))
 files$partition<-ifelse(files$tile%in%validation_tiles,'validation','train')
 stamps<-lapply(files$path,function(p)readRDS(paste0(p,'.rds'))$stamp)
 if(!all(vapply(stamps,function(x)identical(x$config,stamps[[1]]$config),logical(1))))stop('mixed feature preprocessing configurations')
 schema<-if(is.null(feature_schema))stamps[[1]]$config$feature_schema else feature_schema
 if(is.null(schema))schema<-pointnext_dales_schema(stamps[[1]]$config$k)
 if(!is.list(schema)||!length(schema$names)||length(schema$center)!=length(schema$names)||length(schema$scale)!=length(schema$names)||any(!is.finite(schema$scale))||any(schema$scale<=0)||any(!is.finite(schema$center)))stop('invalid feature schema')
 schema$preprocessing<-stamps[[1]]$config;schema$software<-readRDS(file.path(feature_dir,'software.rds'))
 cfg<-list(version=1L,algorithm='core-context-instance-banks-v1',source=files,stamps=stamps,contract=contract,point_budget=point_budget,banks=banks,crops_per_tile=crops_per_tile,validation_crops_per_tile=validation_crops_per_tile,uniform_fraction=uniform_fraction,validation_tiles=validation_tiles,schema=schema)
 dir.create(output_dir,recursive=TRUE,showWarnings=FALSE);config_path<-file.path(output_dir,'config.rds')
 if(file.exists(config_path)){if(!identical(readRDS(config_path),cfg))stop('experiment crop configuration mismatch')}else .atomic_rds(cfg,config_path)
 all<-list();counts<-rep(0,8)
 for(i in seq_len(nrow(files))) {
  row<-files[i,];folder<-file.path(output_dir,row$partition,row$tile);dir.create(folder,recursive=TRUE,showWarnings=FALSE);marker<-file.path(folder,'complete.rds')
  if(file.exists(marker)){info<-readRDS(marker)}else {
   if(row$points>max_tile_points)stop('tile exceeds preprocessing point limit')
   message('experiment crops ',row$partition,'/',row$tile)
   d<-.dales_read_feature_data(row$path,c('X','Y','Z','SemClass','InsClass','PointID',schema$names),schema=schema)
   if(!all(schema$names%in%names(d)))stop('feature columns missing: ',paste(setdiff(schema$names,names(d)),collapse=', '))
   xyz<-as.matrix(d[,c('X','Y','Z'),with=FALSE]);eligible<-which(d$SemClass%in%1:8)
   pools<-split(eligible,d$SemClass[eligible]);rare<-intersect(3:7,sort(unique(d$SemClass[eligible])))
   instances<-lapply(pools,function(pool){valid<-d$InsClass[pool]>0L;if(!any(valid))return(NULL);split(pool[valid],d$InsClass[pool[valid]])})
   if(!all(d$PointID==seq_len(nrow(d))))stop('original record IDs changed')
   n_banks<-if(row$partition=='train')banks else 1L;rows<-list();tile_counts<-rep(0,8);jobs<-list()
   for(bank in seq_len(n_banks)) {
    set.seed(seed+i*1000L+bank);n<-if(row$partition=='train')crops_per_tile else validation_crops_per_tile
    labels<-rep(NA_integer_,n);n_rare<-if(length(rare))as.integer(round(n*(1-uniform_fraction)))else 0L
    if(n_rare)labels[seq_len(n_rare)]<-sample(rep(rare,length.out=n_rare))
    anchors<-vapply(labels,function(label)if(is.na(label))eligible[sample.int(length(eligible),1)]else .instance_center(label,pools,instances),integer(1))
    jobs[[bank]]<-list(anchors=anchors,centers=(floor(xyz[anchors,1:2,drop=FALSE]/core_size)+.5)*core_size)
   }
   neighborhoods<-.Call('pn_dales_crop_indices',xyz,do.call(rbind,lapply(jobs,function(x)x$centers)),as.double(crop_radius),PACKAGE='cloudweaverR')
   offset<-0L;validation_seen<-numeric()
   for(bank in seq_len(n_banks)) {
    set.seed(seed+i*1000L+bank+100000L);n<-length(jobs[[bank]]$anchors)
    for(j in seq_len(n)) {
      anchor<-jobs[[bank]]$anchors[j];center<-jobs[[bank]]$centers[j,];cell<-floor(center/core_size)
      ids<-sort(neighborhoods[[offset+j]])
      is_core<-xyz[ids,1]>=cell[1]*core_size & xyz[ids,1]<(cell[1]+1)*core_size & xyz[ids,2]>=cell[2]*core_size & xyz[ids,2]<(cell[2]+1)*core_size
      core<-ids[is_core];chunk<-(match(anchor,core)-1L)%/%core_budget;key<-paste(cell[1],cell[2],chunk,sep='_')
     targets<-core[seq.int(chunk*core_budget+1L,min(length(core),(chunk+1L)*core_budget))]
     context<-ids[!is_core]
     # Fallback only when the surrounding cylinder contains no noncore points.
     if(!length(context))context<-core
     if(length(context)>context_pool_size)context<-context[sample.int(length(context),context_pool_size)]
     r<-function(ix)cbind(d$PointID[ix],xyz[ix,,drop=FALSE],as.matrix(d[ix,schema$names,with=FALSE]))
     crop<-.core_context_rows(r(targets),r(context),point_budget,contract$context_cell_size)
     point_ids<-crop$rows[,1];original<-as.integer(point_ids)
     if(row$partition=='validation') {
      crop$supervise<-crop$supervise & !point_ids%in%validation_seen
      validation_seen<-union(validation_seen,point_ids[crop$supervise])
     }
     block<-list(xyz=crop$rows[,2:4,drop=FALSE],features=crop$rows[,-(1:4),drop=FALSE],labels=as.integer(d$SemClass[original]),supervise=crop$supervise,point_id=point_ids,site=row$tile,source=row$path,center=center,core_key=key,bank=bank)
     tile_counts<-tile_counts+tabulate(block$labels[block$supervise],nbins=8)
     dest<-file.path(folder,sprintf('bank-%02d-crop-%04d.rds',bank,j));.atomic_rds(block,dest)
     rows[[length(rows)+1L]]<-data.frame(partition=row$partition,site=row$tile,bank=bank,path=dest,targets=sum(crop$supervise),core_key=key,anchor_class=d$SemClass[anchor],anchor_instance=d$InsClass[anchor])
    }
    offset<-offset+n
   }
   info<-list(manifest=do.call(rbind,rows),counts=tile_counts);.atomic_rds(info,marker);rm(d,xyz,pools,instances,neighborhoods);gc()
  }
  all[[length(all)+1L]]<-info$manifest;if(row$partition=='train')counts<-counts+info$counts
 }
 manifest<-do.call(rbind,all);datasets<-list()
 for(part in c('train','validation')) {
  paths<-lapply(seq_len(if(part=='train')banks else 1L),function(bank)manifest$path[manifest$partition==part & manifest$bank==bank])
  sites<-manifest$site[manifest$partition==part & manifest$bank==1L]
  ds<-pointnext_dataset(paths[[1]],sites,point_budget,schema)
  if(part=='train')ds$banks<-paths
  ds$signature<-digest::digest(list(cfg,part,paths),algo='sha256');datasets[[part]]<-ds
 }
 weights<-pmin(1/sqrt(pmax(counts/sum(counts),1e-6)),30);weights<-weights/mean(weights)
 result<-list(datasets=datasets,manifest=manifest,config=cfg,contract=contract,class_weights=weights,training_target_counts=counts)
 .atomic_rds(result,file.path(output_dir,'datasets.rds'));utils::write.csv(manifest,file.path(output_dir,'manifest.csv'),row.names=FALSE);result
}
