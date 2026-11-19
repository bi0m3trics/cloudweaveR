.dales_hag_stats <- function(x) {
 list(range=range(x),below_minus_half=mean(x < -0.5),quantiles=stats::quantile(x,c(0,.01,.5,.99,1)))
}
# DALES labels are never used to estimate terrain or geometric predictors.
pointnext_dales_classes <- function() data.frame(code=0:8,name=c('unknown','ground','vegetation','cars','trucks','power_lines','fences','poles','buildings'))
pointnext_geometry <- function(xyz,k=20L,threads=8L) {
 xyz<-as.matrix(xyz);storage.mode(xyz)<-'double'
 .Call('pn_dales_geometry',xyz,as.integer(k),as.integer(threads),PACKAGE='cloudweaverR')
}
pointnext_convert_dales <- function(input_root,output_dir,scale=1e-5,splits=c('train','test')) {
 dir.create(output_dir,recursive=TRUE,showWarnings=FALSE);all<-list()
 for(split in splits) {
  files<-sort(list.files(file.path(input_root,split),pattern='^[^.].*[.]ply$',full.names=TRUE))
  if(!length(files))stop('No DALES PLY files in ',split)
  dir.create(file.path(output_dir,split),recursive=TRUE,showWarnings=FALSE)
  for(file in files) {
   dest<-file.path(output_dir,split,sub('[.]ply$','.las',basename(file)));meta<-paste0(dest,'.rds')
   stamp<-list(source=normalizePath(file,winslash='/'),size=file.info(file)$size,mtime=as.numeric(file.info(file)$mtime),scale=scale,format='DALES-LAS-v1')
   if(file.exists(dest)&&file.exists(meta)) {
    info<-readRDS(meta);if(!identical(info$stamp,stamp))stop('Conversion source/config changed: ',file)
   }else {
    tmp<-paste0(dest,'.tmp.las');t<-proc.time()[['elapsed']]
    stats<-.Call('pn_dales_convert',file,tmp,as.double(scale),PACKAGE='cloudweaverR')
    source_sha256<-digest::digest(file=file,algo='sha256')
    if(!file.rename(tmp,dest))stop('LAS conversion commit failed: ',dest)
    info<-list(stamp=stamp,source_sha256=source_sha256,output=normalizePath(dest,winslash='/'),stats=stats,seconds=proc.time()[['elapsed']]-t)
    .atomic_rds(info,meta)
   }
   all[[length(all)+1L]]<-data.frame(split=split,tile=sub('[.]ply$','',basename(file)),points=info$stats$points,path=info$output,source_sha256=info$source_sha256,seconds=info$seconds)
   message('converted ',split,'/',basename(file),' (',format(info$stats$points,big.mark=','),' points)')
  }
 }
 manifest<-do.call(rbind,all);.atomic_rds(manifest,file.path(output_dir,'manifest.rds'));utils::write.csv(manifest,file.path(output_dir,'manifest.csv'),row.names=FALSE);manifest
}
pointnext_dales_features <- function(converted_dir,output_dir,ground_method=c('csf','ptd'),ground_args=list(),k=20L,threads=8L,hag_k=8L,hag_rmax=200,hag_method=c('raster_tin','knnidw'),terrain_resolution=.5,ground_grid=1,output_format=c('laz','las'),max_tile_points=2e7,tiles=NULL,feature_schema=cloudweaver_wui_schema('eigen13')) {
 if(!requireNamespace('lidR',quietly=TRUE)||!requireNamespace('rlas',quietly=TRUE))stop('lidR and rlas are required')
 ground_method<-match.arg(ground_method);output_format<-match.arg(output_format);hag_method<-match.arg(hag_method)
 manifest<-readRDS(file.path(converted_dir,'manifest.rds'));if(!is.null(tiles))manifest<-manifest[manifest$tile%in%tiles,,drop=FALSE]
 if(!nrow(manifest))stop('No selected tiles')
 if(!is.list(feature_schema)||!length(feature_schema$names)||!identical(feature_schema$names[1:4],c('X','Y','Z','hag')))stop('Invalid DALES feature schema')
 config<-list(version=2L,ground_method=ground_method,ground_args=ground_args,k=as.integer(k),threads=as.integer(threads),hag_method=hag_method,terrain_resolution=terrain_resolution,ground_grid=ground_grid,hag_k=hag_k,hag_rmax=hag_rmax,output_format=output_format,lidR=as.character(utils::packageVersion('lidR')),feature_schema=feature_schema)
 dir.create(output_dir,recursive=TRUE,showWarnings=FALSE);outputs<-list()
 software<-vapply(c('lidR','rlas','RCSF','RcppEigen'),function(p)if(requireNamespace(p,quietly=TRUE))as.character(utils::packageVersion(p))else 'not installed',character(1))
 software_path<-file.path(output_dir,'software.rds')
 if(file.exists(software_path)){if(!identical(readRDS(software_path),software))stop('Feature software stack changed; use a new output folder')}else .atomic_rds(software,software_path)
 for(i in seq_len(nrow(manifest))) {
  row<-manifest[i,];if(row$points>max_tile_points)stop('Tile exceeds configured point limit; partition it before preprocessing: ',row$tile)
  dir.create(file.path(output_dir,row$split),recursive=TRUE,showWarnings=FALSE)
  dest<-file.path(output_dir,row$split,paste0(row$tile,'.',output_format));meta<-paste0(dest,'.rds');stamp<-list(config=config,source=row$source_sha256)
  if(file.exists(dest)&&file.exists(meta)) {
   info<-readRDS(meta);if(!identical(info$stamp,stamp))stop('Feature configuration/source mismatch: ',row$tile)
  }else {
   start<-proc.time()[['elapsed']];message('features start ',row$split,'/',row$tile)
   las<-lidR::readLAS(row$path)
   if(lidR::is.empty(las)||nrow(las@data)!=row$points||!all(c('SemClass','InsClass','RawIntensity','PointID')%in%names(las@data)))stop('Invalid converted DALES LAS')
   if(!all(las$PointID==seq_len(nrow(las@data))))stop('Original point order/IDs changed')
   # Reset ONLY estimated LAS ground classification; SemClass/InsClass remain original labels.
   las@data$Classification<-rep(1L,nrow(las@data))
   args<-if(ground_method=='csf')utils::modifyList(list(sloop_smooth=FALSE,class_threshold=.5,cloth_resolution=1,rigidness=2L,iterations=500L),ground_args)else ground_args
   algorithm<-do.call(if(ground_method=='csf')lidR::csf else lidR::ptd,args)
   lidR::set_lidr_threads(threads)
   las<-lidR::classify_ground(las,algorithm,last_returns=FALSE)
   ground_seconds<-proc.time()[['elapsed']]-start
   estimated<-las$Classification==2L;if(sum(estimated)<3)stop('Too few estimated ground points: ',row$tile)
   message('ground complete ',row$tile,' in ',round(ground_seconds,1),' seconds')
   hag_start<-proc.time()[['elapsed']]
   xyz<-as.matrix(las@data[,c('X','Y','Z'),with=FALSE])
   if(hag_method=='raster_tin') {
    if(!requireNamespace('terra',quietly=TRUE))stop('terra required for raster TIN HAG')
    ids<-.Call('pn_dales_ground_grid',xyz,estimated,as.double(ground_grid),PACKAGE='cloudweaverR')
    terrain_points<-lidR::LAS(data.frame(X=xyz[ids,1],Y=xyz[ids,2],Z=xyz[ids,3],Classification=2L),check=FALSE)
    terrain_points[['Z scale factor']]<-las[['Z scale factor']]
    r<-terrain_resolution
    template<-terra::rast(xmin=floor(min(xyz[,1])/r)*r,xmax=(floor(max(xyz[,1])/r)+1)*r,ymin=floor(min(xyz[,2])/r)*r,ymax=(floor(max(xyz[,2])/r)+1)*r,resolution=r)
    dtm<-lidR::rasterize_terrain(terrain_points,res=template,algorithm=lidR::tin(),use_class=2L,shape='bbox',pkg='terra')
    las<-lidR::height_above_ground(las,dtm)
    rm(terrain_points,dtm,template,ids)
   }else las<-lidR::height_above_ground(las,lidR::knnidw(k=hag_k,p=2,rmax=hag_rmax),use_class=2L)
   if(any(!is.finite(las$hag)))stop('HAG interpolation failed; inspect ground and hag_rmax: ',row$tile)
   hag_seconds<-proc.time()[['elapsed']]-hag_start
   message('HAG complete ',row$tile,' in ',round(hag_seconds,1),' seconds')
   geom_start<-proc.time()[['elapsed']]
   if(identical(feature_schema$geometry$method,'balanced_cube')) {
    g<-feature_schema$geometry
    geom<-pointnext_geometry_balanced(xyz,neighborhood=g$neighborhood,cell_size=g$cell_size,origin=g$origin,threads=threads)
   }else if(identical(feature_schema$geometry$method,'knn')) {
    geom<-pointnext_geometry(xyz,k,threads)
   }else stop('Unsupported DALES geometry method: ',feature_schema$geometry$method)
   geometry_seconds<-proc.time()[['elapsed']]-geom_start
   message('geometry complete ',row$tile,' in ',round(geometry_seconds,1),' seconds')
   # Use float32 extra dimensions for features; original XYZ and labels stay unchanged.
   geometry_names<-intersect(c('Linearity','Planarity','Sphericity','Anisotropy','Nx','Ny','Nz'),colnames(geom))
   for(name in geometry_names)las<-lidR::add_lasattribute_manual(las,geom[,name],name,paste(feature_schema$geometry$method,name),'float')
   if('Verticality'%in%feature_schema$names) {
    verticality<-ifelse(geom[,'NormalValid']==1,1-abs(geom[,'Nz']),0)
    las<-lidR::add_lasattribute_manual(las,verticality,'Verticality','One minus absolute normal Z; zero when invalid','float')
   }
   las<-lidR::add_lasattribute_manual(las,as.integer(geom[,'NormalValid']),'NormalValid','1 for a unique covariance normal','uchar')
   if('GeometryValid'%in%colnames(geom))las<-lidR::add_lasattribute_manual(las,as.integer(geom[,'GeometryValid']),'GeometryValid','1 for valid covariance shape','uchar')
   if('NeighborRadius'%in%colnames(geom))las<-lidR::add_lasattribute_manual(las,geom[,'NeighborRadius'],'GeomRadius','kth neighbor distance (m)','float')
   if('OccupiedCells'%in%colnames(geom))las<-lidR::add_lasattribute_manual(las,as.integer(geom[,'OccupiedCells']),'GeomCells','Occupied geometry cells','int')
   if('IntensityNormalized'%in%feature_schema$names) {
    contract<-feature_schema$intensity
    if(!inherits(contract,'cloudweaver_intensity_contract')||!contract$source%in%names(las@data))stop('DALES intensity source is absent: ',contract$source)
    normalized<-cloudweaver_standardize_intensity(las@data[[contract$source]],contract)
    clipped<-attr(normalized,'clipped');normalized<-as.numeric(normalized)
    if(clipped>0)message('intensity clipped ',row$tile,': ',clipped,' points')
    las<-lidR::add_lasattribute_manual(las,normalized,'IntensityNormalized','Explicitly calibrated intensity on [0,1]','float')
   }
   semantic<-las$SemClass;truth<-semantic==1L;hag_stats<-.dales_hag_stats(las$hag)
   support_name<-if('OccupiedCells'%in%colnames(geom))'OccupiedCells'else'NeighborRadius'
   qa<-list(ground_points=sum(estimated),ground_precision=if(sum(estimated))sum(estimated&truth)/sum(estimated)else NA_real_,ground_recall=if(sum(truth))sum(estimated&truth)/sum(truth)else NA_real_,hag_range=hag_stats$range,hag_below_minus_half_meter=hag_stats$below_minus_half,hag_quantiles=hag_stats$quantiles,anisotropy_range=range(geom[,'Anisotropy']),normal_valid_fraction=mean(geom[,'NormalValid']>0),geometry_support=support_name,geometry_support_quantiles=stats::quantile(geom[,support_name],c(.01,.5,.99,1)),intensity_contract=feature_schema$intensity,semantic_counts=table(factor(semantic,levels=0:8)))
   tmp<-paste0(dest,'.tmp.',output_format);write_start<-proc.time()[['elapsed']];lidR::writeLAS(las,tmp,index=FALSE)
   if(!file.rename(tmp,dest))stop('Feature output commit failed')
   info<-list(stamp=stamp,output=normalizePath(dest,winslash='/'),points=nrow(las@data),host_memory=.Call('pn_memory',PACKAGE='cloudweaverR'),qa=qa,timing=list(ground=ground_seconds,hag=hag_seconds,geometry=geometry_seconds,write=proc.time()[['elapsed']]-write_start,total=proc.time()[['elapsed']]-start))
   .atomic_rds(info,meta);rm(las,geom,xyz);gc()
  }
  outputs[[length(outputs)+1L]]<-data.frame(split=row$split,tile=row$tile,points=info$points,path=info$output,seconds=info$timing$total,ground_precision=info$qa$ground_precision,ground_recall=info$qa$ground_recall)
  message('features complete ',row$tile,' in ',round(info$timing$total,1),' seconds')
 }
 result<-do.call(rbind,outputs);stem<-if(is.null(tiles))'manifest'else paste0('subset-',digest::digest(sort(tiles)))
 .atomic_rds(result,file.path(output_dir,paste0(stem,'.rds')));utils::write.csv(result,file.path(output_dir,paste0(stem,'.csv')),row.names=FALSE);result
}
pointnext_dales_schema <- function(k=20L,include_intensity=FALSE,intensity_scale=65535) {
 schema<-list(names=c('X','Y','Z','hag','Anisotropy','Nx','Ny','Nz'),center=rep(0,8),scale=c(3,3,3,30,1,1,1,1),units=c('local m','local m','local m','m','unitless','unit vector','unit vector','unit vector'),missing='error',coordinate_channels=1:3,geometry=list(method='knn',k=as.integer(k),normal_orientation='positive Z; canonical horizontal sign'))
 if(include_intensity) {
  if(length(intensity_scale)!=1||!is.finite(intensity_scale)||intensity_scale<=0)stop('intensity_scale must be positive and finite')
  schema$names<-c(schema$names,'RawIntensity');schema$center<-c(schema$center,0);schema$scale<-c(schema$scale,intensity_scale);schema$units<-c(schema$units,'original DALES integer intensity')
 }
 schema
}

pointnext_dales_s <- function(radius=3,device='cuda',neighbors=32L,feature_schema=pointnext_dales_schema(),radius_schedule=c('fixed','hierarchical'),crop_contract=NULL) {
 radius_schedule<-match.arg(radius_schedule);scaling<-if(radius_schedule=='fixed')1 else 2
 base<-if(radius_schedule=='fixed')radius else radius/8
 model<-pointnext_s(length(feature_schema$names),classes=1:8,device=device,radius=base,radius_scaling=scaling,neighbors=neighbors,feature_schema=feature_schema)
 model$config$preset<-'pointnext-s-dales';model$config$grouping<-list(method='ball',stage_radii=base*scaling^(0:3),max_neighbors=neighbors)
 if(!is.null(crop_contract))model$config$crop_contract<-crop_contract
 model
}

pointnext_prepare_dales <- function(feature_dir,output_dir,point_budget=4096L,crop_radius=8,crops_per_tile=64L,validation_fraction=.2,seed=2026L,center_sampling=c('class_balanced','uniform')) {
 if(!requireNamespace('lidR',quietly=TRUE))stop('lidR required')
 center_sampling<-match.arg(center_sampling)
 if(point_budget<256||crop_radius<=0||crops_per_tile<1||validation_fraction<=0||validation_fraction>=1)stop('invalid DALES crop configuration')
 files<-readRDS(file.path(feature_dir,'manifest.rds'));training_tiles<-sort(files$tile[files$split=='train']);set.seed(seed)
 val_tiles<-sort(sample(training_tiles,max(1L,ceiling(length(training_tiles)*validation_fraction))))
 files$partition<-ifelse(files$split=='test','test',ifelse(files$tile%in%val_tiles,'validation','train'))
 feature_stamps<-lapply(files$path,function(path)readRDS(paste0(path,'.rds'))$stamp)
  if(!all(vapply(feature_stamps,function(x)identical(x$config,feature_stamps[[1]]$config),logical(1))))stop('Mixed geometric feature configurations')
  schema<-feature_stamps[[1]]$config$feature_schema
  if(is.null(schema))schema<-pointnext_dales_schema(feature_stamps[[1]]$config$k)
  schema$preprocessing<-feature_stamps[[1]]$config;schema$software<-readRDS(file.path(feature_dir,'software.rds'))
 cfg<-list(version=1L,source=files[,c('split','tile','path')],feature_stamps=feature_stamps,point_budget=point_budget,crop_radius=crop_radius,crops_per_tile=crops_per_tile,center_sampling=center_sampling,seed=seed,validation_tiles=val_tiles,schema=schema)
 dir.create(output_dir,recursive=TRUE,showWarnings=FALSE);config_path<-file.path(output_dir,'config.rds')
 if(file.exists(config_path)){if(!identical(readRDS(config_path),cfg))stop('DALES crop run configuration mismatch')}else .atomic_rds(cfg,config_path)
 all<-list();counts<-rep(0,8);crop_counts<-rep(0,8)
 for(i in seq_len(nrow(files))) {
  row<-files[i,];folder<-file.path(output_dir,row$partition,row$tile);dir.create(folder,recursive=TRUE,showWarnings=FALSE);marker<-file.path(folder,'complete.rds')
  if(file.exists(marker)) {info<-readRDS(marker)}else {
   stale<-list.files(folder,pattern='^crop-.*[.]rds([.]tmp)?$',full.names=TRUE)
   if(length(stale))unlink(stale)
   message('crops ',row$partition,'/',row$tile);set.seed(seed+i)
   las<-lidR::readLAS(row$path);d<-las@data;xyz<-as.matrix(d[,c('X','Y','Z'),with=FALSE]);eligible<-which(d$SemClass%in%1:8)
   if(row$partition=='train' && center_sampling=='class_balanced') {
    present<-sort(unique(d$SemClass[eligible]));labels<-sample(rep(present,length.out=crops_per_tile))
    pools<-split(eligible,d$SemClass[eligible])
    center_ids<-vapply(labels,function(label){pool<-pools[[as.character(label)]];pool[sample.int(length(pool),1)]},integer(1));rm(pools)
   }else center_ids<-eligible[sample.int(length(eligible),crops_per_tile,replace=length(eligible)<crops_per_tile)]
   centers<-xyz[center_ids,1:2,drop=FALSE]
   neighborhoods<-.Call('pn_dales_crop_indices',xyz,centers,as.double(crop_radius),PACKAGE='cloudweaverR')
   blocks<-character();sample_counts<-rep(0,8)
   for(j in seq_along(neighborhoods)) {
    ix<-neighborhoods[[j]];if(length(ix)<256)next
    if(length(ix)>point_budget)ix<-sample(ix,point_budget)
    if(!center_ids[j]%in%ix)ix[1]<-center_ids[j]
    # Stable equal-size training crops: repeat only when the local crop is smaller than the budget.
    if(length(ix)<point_budget)ix<-c(ix,sample(ix,point_budget-length(ix),replace=TRUE))
    block<-list(xyz=xyz[ix,,drop=FALSE],features=as.matrix(d[ix,schema$names,with=FALSE]),labels=as.integer(d$SemClass[ix]),point_id=d$PointID[ix],site=row$tile,source=row$path)
    sample_counts<-sample_counts+tabulate(block$labels,nbins=8)
    dest<-file.path(folder,sprintf('crop-%04d.rds',j));tmp<-paste0(dest,'.tmp');saveRDS(block,tmp,compress=FALSE);if(!file.rename(tmp,dest))stop('crop commit failed');blocks<-c(blocks,dest)
   }
   info<-list(blocks=blocks,crop_counts=sample_counts,counts=as.numeric(table(factor(d$SemClass,levels=1:8))));.atomic_rds(info,marker);rm(las,d,xyz,neighborhoods);gc()
  }
  if(row$partition=='train'){counts<-counts+info$counts;crop_counts<-crop_counts+info$crop_counts}
  all[[length(all)+1L]]<-data.frame(partition=row$partition,site=row$tile,path=info$blocks)
 }
 manifest<-do.call(rbind,all);datasets<-lapply(c('train','validation','test'),function(part){rows<-manifest[manifest$partition==part,];pointnext_dataset(rows$path,rows$site,point_budget,schema)});names(datasets)<-c('train','validation','test')
 result<-list(datasets=datasets,manifest=manifest,config=cfg,training_class_counts=counts,training_crop_class_counts=crop_counts,class_weights=(1/sqrt(pmax(crop_counts/sum(crop_counts),1e-6))))
 result$class_weights<-pmin(result$class_weights,30);result$class_weights<-result$class_weights/mean(result$class_weights)
 .atomic_rds(result,file.path(output_dir,'datasets.rds'));utils::write.csv(manifest,file.path(output_dir,'manifest.csv'),row.names=FALSE);result
}
