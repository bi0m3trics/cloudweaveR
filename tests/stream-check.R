if(nzchar(Sys.getenv('POINTNEXT_NATIVE_DLL')) && torch::torch_is_installed() && torch::cuda_is_available()) {
.read_records<-getFromNamespace('.read_records','cloudweaverR')
library(cloudweaverR);library(torch)
if(dir.exists('R'))for(f in c('backend','ops','model','augmentation','losses','crops','training','prediction'))source(paste0('R/',f,'.R'))
cloudweaverR:::pointnext_native_load(Sys.getenv('POINTNEXT_NATIVE_DLL'));set.seed(18);torch_manual_seed(18)
schema<-list(names='Intensity',center=0,scale=65535,units='LAS uint16',missing='error')
m<-cloudweaverR:::pointnext_s(1,classes=c(2L,7L),device='cuda',feature_schema=schema)
xyz<-cbind(1000000+runif(513,0,3),4000000+runif(513,0,3),runif(513));features<-matrix(runif(513,0,65535),ncol=1)
make_reader<-function(){offset<-0L;function(n){if(offset>=nrow(xyz))return(NULL);ix<-seq.int(offset+1,min(nrow(xyz),offset+n));offset<<-max(ix);list(id=as.double(ix),xyz=xyz[ix,,drop=FALSE],features=features[ix,,drop=FALSE])}}
outdir<-tempfile('pointnext-stream-');dir.create(outdir)
r<-cloudweaverR:::predict_pointnext_stream(m,make_reader(),outdir,'synthetic',tile_size=2,halo=.5,point_budget=256,read_points=100,probabilities=TRUE,batch_size=2)
out<-read.csv(r$output);stopifnot(nrow(out)==513,all(out$coverage>=1),all(out$label%in%c(2,7)),max(abs(rowSums(out[,6:7])-1))<1e-5)
# Independently reduce committed crop contributions to verify probability averaging.
expected<-matrix(0,513,3)
for(path in list.files(outdir,pattern='^prediction_.*bin$',full.names=TRUE)) {con<-file(path,'rb');rows<-.read_records(con,100000,4);close(con);for(i in seq_len(nrow(rows))){id<-rows[i,1];expected[id,1:2]<-expected[id,1:2]+rows[i,2:3]*rows[i,4];expected[id,3]<-expected[id,3]+rows[i,4]}}
stopifnot(max(abs(as.matrix(out[,6:7])-expected[,1:2]/expected[,3]))<1e-6)
tiles<-list.files(outdir,pattern='^prediction_.*bin$',full.names=TRUE);times<-file.info(tiles)$mtime
r2<-cloudweaverR:::predict_pointnext_stream(m,make_reader(),outdir,'synthetic',tile_size=2,halo=.5,point_budget=256,read_points=100,probabilities=TRUE,batch_size=2)
stopifnot(identical(times,file.info(tiles)$mtime),identical(out,read.csv(r2$output)))
stopifnot(inherits(try(cloudweaverR:::predict_pointnext_stream(m,make_reader(),outdir,'other',tile_size=2,halo=.5,point_budget=256,read_points=100),silent=TRUE),'try-error'))
# Actual LAS and LAZ API round trips, preserving original record ordinals.
if(requireNamespace('rlas',quietly=TRUE)) {
 d<-data.frame(X=xyz[,1],Y=xyz[,2],Z=xyz[,3],Intensity=as.integer(features[,1]),ReturnNumber=1L,NumberOfReturns=1L,Classification=2L)
 h<-rlas::header_create(d);for(axis in c('X','Y','Z'))h[[paste(axis,'scale factor')]]<-.001;las<-tempfile(fileext='.las');laz<-tempfile(fileext='.laz');rlas::write.las(las,h,d);rlas::write.las(laz,h,d)
 b<-cloudweaverR:::pointnext_las_reader(las,'Intensity')(100);ref<-rlas::read.las(las)
 stopifnot(identical(b$id,as.double(1:100)),max(abs(b$xyz-as.matrix(ref[1:100,c('X','Y','Z')])))<1e-8)
 a<-cloudweaverR:::predict_pointnext_las(m,las,tempfile('las-run-'),tile_size=2,halo=.5,point_budget=256,read_points=100)
 b<-cloudweaverR:::predict_pointnext_las(m,laz,tempfile('laz-run-'),tile_size=2,halo=.5,point_budget=256,read_points=100)
 stopifnot(a$points==513,b$points==513,a$min_coverage>=1,b$min_coverage>=1)
}
cat('Tiled CUDA prediction, complete coverage, overlap averaging, restart, class mapping, LAS/LAZ round trips passed\n')

} else cat('SKIP: configured native CUDA backend required for this integration test\n')
