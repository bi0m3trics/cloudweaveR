if(requireNamespace('lidR',quietly=TRUE)&&requireNamespace('rlas',quietly=TRUE)) {
 library(cloudweaverR);set.seed(33);folder<-tempfile();dir.create(folder);features<-file.path(folder,'features');dir.create(features)
 n<-512L;xyz<-cbind(runif(n,0,4),runif(n,0,4),runif(n))
 ply<-file.path(folder,'fixture.ply');con<-file(ply,'wb')
 header<-paste(c('ply','format binary_little_endian 1.0',paste('element testing',n),'property float x','property float y','property float z','property int intensity','property int sem_class','property int ins_class','end_header'),collapse='\n')
 writeChar(paste0(header,'\n'),con,eos=NULL)
 for(i in seq_len(n)){writeBin(as.double(xyz[i,]),con,size=4,endian='little');writeBin(as.integer(c((i*127L)%%65536L,(i-1L)%%8L+1L,(i-1L)%/%8L+1L)),con,size=4,endian='little')};close(con)
 raw<-file.path(folder,'source.las');invisible(.Call('pn_dales_convert',ply,raw,1e-5,PACKAGE='cloudweaverR'));las<-lidR::readLAS(raw)
 las<-lidR::add_lasattribute_manual(las,as.double(seq_len(n)),'SourcePointID','Pre-voxel original row ordinal','double')
 attributes<-list(hag=xyz[,3],Anisotropy=rep(.5,n),Nx=rep(0,n),Ny=rep(0,n),Nz=rep(1,n))
 for(name in names(attributes))las<-lidR::add_lasattribute_manual(las,attributes[[name]],name,name,'float')
 manifest<-data.frame(split=c(rep('train',3),'test'),tile=c('A','B','C','forbidden-test'),points=n,path=c(file.path(features,paste0(c('A','B','C'),'.las')),file.path(features,'DO_NOT_OPEN_TEST.laz')))
 for(i in 1:3){getFromNamespace('.cloudweaver_write_las','cloudweaverR')(las,manifest$path[i]);saveRDS(list(stamp=list(config=list(k=20L),source=paste0('fixture',i))),paste0(manifest$path[i],'.rds'))}
 saveRDS(manifest,file.path(features,'manifest.rds'));saveRDS(c(lidR=as.character(utils::packageVersion('lidR'))),file.path(features,'software.rds'))
 output<-file.path(folder,'crops')
 p<-cloudweaverR:::pointnext_prepare_dales_experiment(features,output,point_budget=256L,core_size=2,crop_radius=2,core_budget=128L,context_pool_size=512L,banks=2L,crops_per_tile=3L,validation_crops_per_tile=4L)
 stopifnot(!any(p$manifest$site=='forbidden-test'),length(p$datasets$train$banks)==2,all(lengths(p$datasets$train$banks)==6),!length(intersect(p$datasets$train$sites,p$datasets$validation$sites)))
 seen<-character()
 for(path in p$datasets$validation$blocks){b<-readRDS(path);key<-paste(b$site,b$point_id[b$supervise]);stopifnot(!any(key%in%seen));seen<-c(seen,key);local<-sweep(b$xyz[b$supervise,1:2,drop=FALSE],2,b$center);stopifnot(all(local>=-1 & local<1))}
 restart<-cloudweaverR:::pointnext_prepare_dales_experiment(features,output,point_budget=256L,core_size=2,crop_radius=2,core_budget=128L,context_pool_size=512L,banks=2L,crops_per_tile=3L,validation_crops_per_tile=4L)
 stopifnot(identical(p,restart),inherits(try(cloudweaverR:::pointnext_prepare_dales_experiment(features,output,point_budget=256L,core_size=2,crop_radius=2,core_budget=128L,context_pool_size=512L,banks=3L,crops_per_tile=3L,validation_crops_per_tile=4L),silent=TRUE),'try-error'))
 cat('Crop-cache test exclusion, bank/site isolation, unique validation targets, geometry and restart passed\n')
 schema<-cloudweaverR:::pointnext_dales_schema(include_intensity=TRUE)
 nine<-cloudweaverR:::pointnext_prepare_dales_experiment(features,file.path(folder,'intensity-crops'),point_budget=256L,core_size=2,crop_radius=2,core_budget=128L,context_pool_size=512L,banks=2L,crops_per_tile=3L,validation_crops_per_tile=4L,feature_schema=schema)
 stopifnot(length(nine$config$schema$names)==9,nine$config$schema$scale[9]==65535)
 for(path in unlist(nine$datasets$train$banks)) {
  b<-readRDS(path);stopifnot(ncol(b$features)==9,all(b$features[,9]==las$RawIntensity[b$point_id]),all(b$features[,8]==1))
 }
 pred<-file.path(folder,'predictions.csv');truth<-(seq_len(n)-1L)%%8L+1L
 write.csv(data.frame(source_id='fixture',point_id=seq_len(n),label=truth,confidence=.75,coverage=3),pred,row.names=FALSE)
 segmented<-file.path(folder,'fixture_segmented.laz')
 written<-cloudweaverR:::pointnext_write_segmented_las(raw,pred,segmented,read_points=37L)
 roundtrip<-lidR::readLAS(segmented)
 stopifnot(written$all_points_audited,written$points==n,written$metrics$accuracy==1,all(roundtrip$pred_label==truth),all(roundtrip$RawIntensity==las$RawIntensity),all(roundtrip$SemClass==las$SemClass))
 stopifnot(inherits(try(cloudweaverR:::pointnext_write_segmented_las(raw,pred,segmented),silent=TRUE),'try-error'))
 bad<-utils::read.csv(pred);bad$point_id[2]<-1;write.csv(bad,pred,row.names=FALSE)
 stopifnot(inherits(try(cloudweaverR:::pointnext_write_segmented_las(raw,pred,file.path(folder,'bad.laz')),silent=TRUE),'try-error'),!file.exists(file.path(folder,'bad.laz')))
 cat('Nine-channel intensity banks and streamed pred_label LAZ round-trip passed\n')
}
