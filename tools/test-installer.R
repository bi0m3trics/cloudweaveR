# Fresh-process, base-R installer contracts; no runtime, GPU or downloads needed.
stopifnot(!'torch'%in%loadedNamespaces(),!'cloudweaveR'%in%loadedNamespaces())
source('inst/windows/runtime.R')
fixture<-tempfile('installer-contract-');dir.create(fixture)
root<-file.path(fixture,'install with spaces','0.3.9')
lib<-file.path(fixture,'shared','package');deps<-file.path(fixture,'shared','dependencies')
runtime<-file.path(fixture,'shared','runtime')
files<-c(file.path(lib,'cloudweaveR','native','win-x64','pointnext_native.dll'),
 file.path(root,'models','forest_tls_mls','best.pt'),file.path(root,'models','wui_als','best.pt'))
for(path in files){dir.create(dirname(path),recursive=TRUE,showWarnings=FALSE);file.create(path)}
dir.create(deps,recursive=TRUE);dir.create(runtime,recursive=TRUE)
activation<-cw_activation(root,lib,deps,runtime)
env<-new.env(parent=globalenv());env$library<-function(...)invisible(NULL)
eval(parse(text=activation),env)
stopifnot(Sys.getenv('CUDA')=='12.8',Sys.getenv('TORCH_INSTALL')=='0',
 Sys.getenv('TORCH_HOME')==runtime,Sys.getenv('CLOUDWEAVER_HOME')==root,
 identical(unname(Sys.getenv(c('CLOUDWEAVER_NATIVE_DLL','CLOUDWEAVER_FOREST_MODEL','CLOUDWEAVER_WUI_MODEL'))),files),
 !'torch'%in%loadedNamespaces())
unlink(files[3])
error<-tryCatch(eval(parse(text=activation),env),error=conditionMessage)
stopifnot(is.character(error),grepl('Setup repair',error,fixed=TRUE))
file<-file.path(fixture,'data.txt');writeLines('fixture',file)
index<-data.frame(path='data.txt',size=file.size(file),sha256=unname(tools::sha256sum(file)))
stopifnot(cw_matches(fixture,index))
writeLines('tampered',file);stopifnot(!cw_matches(fixture,index))
invisible(parse('installer/windows/cloudweaveR.Setup/bootstrap.R'))
cat('PASS: activation paths (including spaces), explicit runtime/backend/both weights, incomplete-install rejection and file checksum contracts.\n')
