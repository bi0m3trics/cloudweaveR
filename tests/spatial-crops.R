library(cloudweaverR)
write_records<-getFromNamespace('.write_records','cloudweaverR');read_records<-getFromNamespace('.read_records','cloudweaverR')
set.seed(15);xyz<-cbind(runif(800,-3,3),runif(800,-3,3),runif(800));records<-cbind(seq_len(800),xyz,xyz)
path<-tempfile();write_records(path,records)
pool<-.Call('pn_spatial_context',path,c(0,0),2,32L,7L,99,PACKAGE='cloudweaverR')
pool2<-.Call('pn_spatial_context',path,c(0,0),2,32L,7L,99,PACKAGE='cloudweaverR')
stopifnot(identical(pool,pool2),nrow(pool)==32,anyDuplicated(pool[,1])==0,all(rowSums(pool[,2:3]^2)<4),all(pool[,1]%in%records[,1]))
bad<-tempfile();writeBin(as.double(1:3),bad);stopifnot(inherits(try(.Call('pn_spatial_context',bad,c(0,0),2,32L,7L,1,PACKAGE='cloudweaverR'),silent=TRUE),'try-error'))
if(nzchar(Sys.getenv('POINTNEXT_NATIVE_DLL'))&&torch::cuda_is_available()) {
 library(torch);cloudweaverR:::pointnext_native_load();torch_manual_seed(14)
 contract<-list(version=1L,mode='core_context',core_size=2,crop_radius=2,core_budget=128L,context_pool_size=512L,seed=2026L)
 model<-cloudweaverR:::pointnext_s(3,1:2,device='cuda');model$config$crop_contract<-contract
 reader<-function(){offset<-0L;function(n){if(offset>=800)return(NULL);ix<-seq.int(offset+1L,min(800,offset+n));offset<<-max(ix);list(id=as.double(ix),xyz=xyz[ix,,drop=FALSE],features=xyz[ix,,drop=FALSE])}}
 folder<-tempfile();dir.create(folder);before<-.Random.seed
 report<-cloudweaverR:::predict_pointnext_stream(model,reader(),folder,'spatial-fixture',point_budget=256,read_points=100,batch_size=2,spatial_votes=2,probabilities=TRUE)
 stopifnot(identical(before,.Random.seed));out<-utils::read.csv(report$output)
 stopifnot(report$points==800,report$min_coverage==2,all(out$coverage==2),identical(out$point_id,1:800),max(abs(rowSums(out[,6:7])-1))<1e-5)
 expected<-matrix(0,800,3)
 for(file in list.files(folder,pattern='^prediction_.*[.]bin$',full.names=TRUE)) {con<-file(file,'rb');rows<-read_records(con,100000,4);close(con);for(i in seq_len(nrow(rows))){id<-rows[i,1];expected[id,1:2]<-expected[id,1:2]+rows[i,2:3]*rows[i,4];expected[id,3]<-expected[id,3]+rows[i,4]}}
 stopifnot(max(abs(as.matrix(out[,6:7])-expected[,1:2]/expected[,3]))<1e-6)
 second<-cloudweaverR:::predict_pointnext_stream(model,reader(),folder,'spatial-fixture',point_budget=256,read_points=100,batch_size=2,spatial_votes=2,probabilities=TRUE)
 stopifnot(identical(out,utils::read.csv(second$output)))
 altered<-contract;altered$seed<-3L;stopifnot(inherits(try(cloudweaverR:::predict_pointnext_stream(model,reader(),tempfile(),'x',point_budget=256,crop_contract=altered),silent=TRUE),'try-error'))
 hierarchical<-cloudweaverR:::pointnext_dales_s(device='cuda',radius_schedule='hierarchical',crop_contract=contract)
 stopifnot(identical(vapply(1:4,function(i)hierarchical$encoder[[i]]$radius,numeric(1)),c(.375,.75,1.5,3)))
 cat('Spatial core coverage, two-vote averaging, RNG preservation, restart and hierarchical radii passed\n')
}
