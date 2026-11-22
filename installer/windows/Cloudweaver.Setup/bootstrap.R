# Base-R offline installer. Launcher verifies all payload checksums first.
args<-commandArgs(TRUE)
value_after<-function(flag,required=TRUE){i<-match(flag,args);if(is.na(i)||i==length(args)){if(required)stop('Missing ',flag);return(NULL)};args[i+1L]}
package_path<-normalizePath(value_after('--package'),winslash='/',mustWork=TRUE)
action<-value_after('--action');stopifnot(action%in%c('install','repair'))
payload<-dirname(package_path);manifest<-readRDS(file.path(payload,'deployment.rds'))
series<-paste(R.version$major,strsplit(R.version$minor,'[.]')[[1]][1],sep='.')
if(.Platform$OS.type!='windows'||.Machine$sizeof.pointer!=8L||series!=manifest$r_series)
 stop('This binary bundle requires 64-bit Windows R ',manifest$r_series,'.x. Current R: ',R.version.string)
base<-Sys.getenv('CLOUDWEAVER_INSTALL_ROOT',file.path(Sys.getenv('LOCALAPPDATA'),'cloudweaverR'))
root<-file.path(base,manifest$package);dir.create(root,recursive=TRUE,showWarnings=FALSE)
root<-normalizePath(root,winslash='/',mustWork=TRUE)
library_dir<-file.path(root,'library');dir.create(library_dir,showWarnings=FALSE)
copy_tree<-function(source,destination){
 if(!dir.exists(source))stop('Missing payload directory: ',source)
 dir.create(destination,recursive=TRUE,showWarnings=FALSE)
 items<-list.files(source,full.names=TRUE,all.files=TRUE,no..=TRUE)
 if(length(items)&&!all(file.copy(items,destination,recursive=TRUE,overwrite=TRUE,copy.date=TRUE)))
  stop('Could not copy ',source,'. Close R sessions using this installation, then run repair.')
}
message('Installing private dependencies and runtime in ',root)
copy_tree(file.path(payload,'R-library'),library_dir)
copy_tree(file.path(payload,'torch-runtime'),file.path(root,'torch-runtime'))
copy_tree(file.path(payload,'models'),file.path(root,'models'))
.libPaths(c(library_dir,.Library))
Sys.setenv(TORCH_HOME=file.path(root,'torch-runtime'),R_LIBS=library_dir,R_LIBS_USER=library_dir)
install.packages(package_path,repos=NULL,type='win.binary',lib=library_dir,dependencies=FALSE)
for(p in names(manifest$dependencies))
 if(utils::packageVersion(p,lib.loc=library_dir)!=package_version(manifest$dependencies[[p]]))stop('Dependency version mismatch: ',p)
suppressPackageStartupMessages(library(cloudweaverR,lib.loc=library_dir))
cloudweaverR:::pointnext_native_load();proof<-cloudweaverR:::pointnext_gpu_check()
stopifnot(isTRUE(proof$proof$forward),isTRUE(proof$proof$gradient),
          isTRUE(proof$point_operations),isTRUE(proof$convolution_backward))
for(family in names(manifest$models)){
 path<-file.path(root,'models',family,'best.pt');model<-cloudweaver_load_model(path,device='cpu')
 stopifnot(identical(model$config$family,family));rm(model)
}
activation<-c(sprintf('.libPaths(c(%s, .libPaths()))',deparse(library_dir)),
              sprintf('Sys.setenv(TORCH_HOME=%s)',deparse(file.path(root,'torch-runtime'))),
              sprintf('Sys.setenv(R_LIBS=paste(.libPaths(),collapse=.Platform$path.sep), R_LIBS_USER=%s)',deparse(library_dir)),
              'library(cloudweaverR)')
writeLines(activation,file.path(root,'activate.R'))
for(name in c('segment-files.R','inventory-file.R')) {
 script<-file.path(dirname(payload),name)
 if(file.exists(script))stopifnot(file.copy(script,root,overwrite=TRUE))
}
cloudweaver_arbor_parameters()
saveRDS(list(manifest=manifest,proof=proof,installed_at=format(Sys.time(),tz='UTC',usetz=TRUE),
            path=root),file.path(root,'installation.rds'))
message('Ready. In a fresh R session: source(',deparse(file.path(root,'activate.R')),')')
message('Segmentation script: ',file.path(root,'segment-files.R'))
