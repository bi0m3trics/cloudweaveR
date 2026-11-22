# Run from the cloudweaverR project root. No Python/build-system downloads.
.build_cloudweaver_transfer <- function() {
root<-normalizePath('.',winslash='/');description<-read.dcf(file.path(root,'DESCRIPTION'))
if(description[1,'Package']!='cloudweaverR')stop('Run from the cloudweaverR project root')
if(.Platform$OS.type!='windows')stop('Binary transfer helper currently targets Windows x64; source remains available')
for(package in c('torch','digest','processx'))if(!requireNamespace(package,quietly=TRUE))stop('Install ',package,' first')
if(!torch::torch_is_installed())stop('Install the matching official R torch runtime first')
args<-commandArgs(trailingOnly=TRUE);argument<-function(key,default=NULL){value<-args[startsWith(args,paste0('--',key,'='))];if(length(value))substring(value[1],nchar(key)+4L)else default}
output<-argument('output',file.path(root,'transfer'));dir.create(output,recursive=TRUE,showWarnings=FALSE);output<-normalizePath(output,winslash='/')
checkpoint<-argument('checkpoint');dll<-Sys.getenv('CLOUDWEAVER_NATIVE_DLL')
if(!nzchar(dll))dll<-file.path(root,'native','build','Release','pointnext_native.dll')
if(!file.exists(dll))stop('Build the backend first or set CLOUDWEAVER_NATIVE_DLL')
build_path<-file.path(dirname(dll),'cuda-build.rds')
if(!file.exists(build_path))stop('Verified cuda-build.rds missing beside backend; run tools/build-windows.R before packaging')
build<-readRDS(build_path)
if(!identical(build$sha256,digest::digest(file=dll,algo='sha256')))stop('Backend changed after architecture inspection; rebuild and inspect before packaging')
architecture<-build$architectures
manifest<-list(format='cloudweaverR-native-v1',package=description[1,'Version'],R=R.version.string,platform=R.version$platform,torch=as.character(utils::packageVersion('torch')),libtorch=trimws(readLines(file.path(torch::torch_install_path(),'build-version'),warn=FALSE)),architectures=architecture,sha256=digest::digest(file=dll,algo='sha256'))
manifest$cuda_build<-build
manifest$validation<-list(executed_on='See GPU validation report; compiled targets are not hardware test results',scope='Windows x64 NVIDIA CUDA; CPU reference available; AMD/Intel GPU backends unavailable')
manifest$dependencies<-vapply(c('torch','Rcpp','RcppEigen','digest','lidR','rlas','RCSF','data.table','terra','sf'),function(package)if(requireNamespace(package,quietly=TRUE))as.character(utils::packageVersion(package))else'not installed',character(1))
manifest$nvcc<-if(nzchar(Sys.which('nvcc')))system2(Sys.which('nvcc'),'--version',stdout=TRUE,stderr=TRUE)else'not found'
oldwd<-getwd();on.exit(setwd(oldwd),add=TRUE)
# Keep temporary staging outside the package tree and never change source files.
stage<-tempfile('cloudweave-transfer-');dir.create(stage);temporary_library<-file.path(stage,'library');dir.create(temporary_library)
run<-function(arguments){result<-processx::run(file.path(R.home('bin'),'R.exe'),arguments,error_on_status=FALSE,echo=TRUE);if(result$status!=0)stop('R command failed: ',paste(arguments,collapse=' '))}
Sys.setenv(R_LIBS=paste(.libPaths(),collapse=';'));setwd(output)
run(c('CMD','build',root))
archive<-file.path(output,paste0('cloudweaverR_',description[1,'Version'],'.tar.gz'))
utils::untar(archive,exdir=stage);package_path<-file.path(stage,'cloudweaverR');native<-file.path(package_path,'inst','native','win-x64');dir.create(native,recursive=TRUE)
if(!file.copy(dll,file.path(native,'pointnext_native.dll')))stop('Native DLL staging failed')
saveRDS(manifest,file.path(native,'runtime.rds'))
run(c('CMD','INSTALL','--build','--preclean',paste0('--library=',temporary_library),package_path))
saveRDS(manifest,file.path(output,'runtime-manifest.rds'));writeLines(capture.output(str(manifest)),file.path(output,'runtime-manifest.txt'));file.copy(file.path(root,'docs','transfer.md'),file.path(output,'README.md'),overwrite=TRUE)
if(!is.null(checkpoint)) {
 .libPaths(c(temporary_library,.libPaths()))
 cloudweaverR:::cloudweaver_bundle_model(checkpoint,file.path(output,'model'))
}
setwd(oldwd)
cat('Transfer files written to ',output,'\n',sep='')
}
.build_cloudweaver_transfer()
