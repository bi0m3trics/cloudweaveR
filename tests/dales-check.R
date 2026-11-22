library(cloudweaverR)
# Known planar PCA geometry and comparison to an independent covariance/eigen reference.
set.seed(9);xyz<-cbind(runif(100),runif(100),rep(0,100));g<-cloudweaverR:::pointnext_geometry(xyz,20,2)
stopifnot(max(abs(g[,'Anisotropy']-1))<1e-8,max(abs(g[,'Nz']-1))<1e-8,max(abs(g[,c('Nx','Ny')]))<1e-8)
xyz<-matrix(rnorm(300),ncol=3);g<-cloudweaverR:::pointnext_geometry(xyz,20,2)
for(i in 1:100){idx<-order(rowSums(sweep(xyz,2,xyz[i,])^2))[1:20];e<-eigen(stats::cov(xyz[idx,]))
 stopifnot(abs(g[i,'Anisotropy']-(e$values[1]-e$values[3])/e$values[1])<1e-7,abs(sum(g[i,c('Nx','Ny','Nz')]*e$vectors[,3]))>1-1e-7)}
zero<-cloudweaverR:::pointnext_geometry(matrix(1,20,3),20,2);stopifnot(all(zero[,c('Anisotropy','Nx','Ny','Nz','NormalValid')]==0))
cat('Fused anisotropy/normals reference checks passed\n')

if(dir.exists('R'))source('R/dales.R')
statfun<-if(exists('.dales_hag_stats'))get('.dales_hag_stats')else getFromNamespace('.dales_hag_stats','cloudweaverR')
v<-c(-2,-.2,0,5);before<-v;qa<-statfun(v);stopifnot(identical(v,before),qa$below_minus_half==.25,identical(qa$range,c(-2,5)))

# Small binary DALES PLY fixture exercises labels, instances, intensity clipping and IDs.
if(requireNamespace('rlas',quietly=TRUE)) {
 td<-tempfile('dales-fixture-');dir.create(td);dir.create(file.path(td,'train'));ply<-file.path(td,'train','fixture.ply')
 header<-paste(c('ply','format binary_little_endian 1.0','element testing 9','property float x','property float y','property float z','property int intensity','property int sem_class','property int ins_class','end_header'),collapse='\n')
 con<-file(ply,'wb');writeChar(paste0(header,'\n'),con,eos=NULL)
 intensities<-c(-5L,70000L,100:106)
 for(i in 1:9){writeBin(as.double(c(i/10,i/3,i/7)),con,size=4,endian='little');writeBin(as.integer(c(intensities[i],i-1L,i*100L)),con,size=4,endian='little')};close(con)
 manifest<-cloudweaverR:::pointnext_convert_dales(td,file.path(td,'converted'),splits='train')
 b<-cloudweaverR:::pointnext_las_reader(manifest$path[1],c('X','Y','Z','SemClass','InsClass','RawIntensity','PointID'))(20)
 stopifnot(identical(as.integer(b$attributes$SemClass),0:8),identical(as.integer(b$attributes$InsClass),as.integer(1:9*100)),identical(as.integer(b$attributes$RawIntensity),intensities),identical(b$id,as.double(1:9)),identical(b$attributes$PointID,b$id),b$attributes$Intensity[1]==0,b$attributes$Intensity[2]==65535)
 stopifnot(max(abs(b$xyz-cbind(1:9/10,1:9/3,1:9/7)))<1e-5)
 cat('Binary PLY/LAS extra-byte provenance checks passed\n')
}
