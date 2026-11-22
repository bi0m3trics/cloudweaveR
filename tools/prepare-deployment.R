# Builder-side helper. Uses tested installed Windows dependencies; no network.
args <- commandArgs(TRUE)
if(length(args)!=5L)stop('Usage: prepare-deployment.R ROOT PAYLOAD BUILD_LIBRARY FOREST_CHECKPOINT WUI_CHECKPOINT')
root<-normalizePath(args[1],winslash='/');payload<-normalizePath(args[2],winslash='/')
.libPaths(c(args[3],.libPaths()))
stopifnot(.Platform$OS.type=='windows',requireNamespace('torch'),requireNamespace('digest'))
cloudweaverR:::cloudweaver_bundle_model(args[4],file.path(payload,'models','forest_tls_mls'))
cloudweaverR:::cloudweaver_bundle_model(args[5],file.path(payload,'models','wui_als'))
copy_tree<-function(source,destination) {
 dir.create(destination,recursive=TRUE,showWarnings=FALSE)
 items<-list.files(source,full.names=TRUE,all.files=TRUE,no..=TRUE)
 if(length(items)&&!all(file.copy(items,destination,recursive=TRUE,copy.date=TRUE)))stop('Copy failed: ',source)
}
cloudweaverR::cloudweaver_arbor_parameters()
stopifnot(packageVersion('rlas')=='1.9.5',packageVersion('arbor')=='1.1.5')
roots<-c('arbor','torch','Rcpp','RcppEigen','digest','jsonlite','lidR','rlas','RCSF','geometry','data.table','terra','sf','ps','processx','rgl')
db<-installed.packages()
deps<-unique(c(roots,unlist(tools::package_dependencies(roots,db=db,which=c('Depends','Imports','LinkingTo'),recursive=TRUE))))
if(length(setdiff(deps,c(rownames(db),'R'))))stop('Missing deployment dependencies')
deps<-deps[deps%in%rownames(db)];deps<-deps[is.na(db[deps,'Priority'])]
library_dir<-file.path(payload,'R-library');dir.create(library_dir)
for(p in deps){message('Bundling ',p,' ',db[p,'Version']);copy_tree(file.path(db[p,'LibPath'],p),file.path(library_dir,p))}
runtime<-torch::torch_install_path();runtime_out<-file.path(payload,'torch-runtime');dir.create(runtime_out)
for(folder in c('lib','lib64','bin')) {
 files<-list.files(file.path(runtime,folder),pattern='[.]dll$',full.names=TRUE,ignore.case=TRUE)
 if(length(files)){dir.create(file.path(runtime_out,folder));stopifnot(all(file.copy(files,file.path(runtime_out,folder))))}
}
for(name in c('build-version','build-hash'))if(file.exists(file.path(runtime,name)))stopifnot(file.copy(file.path(runtime,name),runtime_out))
if(dir.exists(file.path(runtime,'share','doc')))copy_tree(file.path(runtime,'share','doc'),file.path(runtime_out,'share','doc'))
for(name in list.files(runtime,pattern='LICENSE|NOTICE|COPYING',ignore.case=TRUE))
 stopifnot(file.copy(file.path(runtime,name),runtime_out,recursive=TRUE))
models<-list()
for(family in c('forest_tls_mls','wui_als')) {
 path<-file.path(payload,'models',family,'best.pt');m<-readRDS(file.path(dirname(path),'manifest.rds'))
 stopifnot(identical(m$config$family,family),identical(m$sha256,digest::digest(file=path,algo='sha256')))
 models[[family]]<-list(checkpoint='best.pt',sha256=m$sha256,epoch=m$epoch,
   original_epoch=m$config$migration$source_epoch,classes=m$config$classes,
   source=if(family=='forest_tls_mls')'Native migration of original ScanSect 2000ep seed43 weights' else sprintf("WUI PointNeXt-S validation checkpoint at epoch %s (%s predictors)",m$epoch,paste(m$config$feature_schema$names,collapse=", ")))
}
manifest<-list(format='cloudweaverR-deployment-v1',package=as.character(packageVersion('cloudweaverR')),
 r_series=paste(R.version$major,strsplit(R.version$minor,'[.]')[[1]][1],sep='.'),
 R=R.version.string,platform=R.version$platform,torch=as.character(packageVersion('torch')),
 libtorch=trimws(readLines(file.path(runtime,'build-version'))),
 dependencies=as.list(setNames(vapply(deps,function(p)as.character(packageVersion(p)),character(1)),deps)),models=models,
 runtime_contents='Runtime DLLs and supplied notices; compiler headers and import libraries are not needed for prediction.',
 validation='Windows 11 / RTX 5080 exercised locally; other compiled targets require the installer GPU proof on that machine.')
saveRDS(manifest,file.path(payload,'deployment.rds'))
jsonlite::write_json(manifest,file.path(payload,'deployment.json'),auto_unbox=TRUE,pretty=TRUE)
message('Offline runtime and ',length(deps),' R dependencies staged.')
