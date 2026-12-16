# Run in a fresh R process against the installed package. No runtime/download needed.
stopifnot(!'torch'%in%loadedNamespaces())
Sys.setenv(CUDA='13.3',TORCH_INSTALL='1',TORCH_HOME=tempfile('missing-torch-'))
if(file.exists('.Rprofile')) {
  sys.source('.Rprofile',envir=new.env(parent=baseenv()))
  stopifnot(!'torch'%in%loadedNamespaces(),Sys.getenv('CUDA')=='12.8',Sys.getenv('TORCH_INSTALL')=='0')
  Sys.setenv(CUDA='13.3',TORCH_INSTALL='1')
}
library(cloudweaveR)
stopifnot(!'torch'%in%loadedNamespaces(),Sys.getenv('CUDA')=='12.8',Sys.getenv('TORCH_INSTALL')=='0')
stopifnot(nrow(cloudweaver_model_families())==2L,!'torch'%in%loadedNamespaces())
points<-rbind(c(0,0,0),c(1,0,0),c(2,0,0))
index<-.Call('pn_forest_knn_index',points,PACKAGE='cloudweaveR')
stopifnot(.Call('pn_forest_knn_query_xyz',index,points[2,,drop=FALSE],1L,PACKAGE='cloudweaveR')==2L,
 !'torch'%in%loadedNamespaces())
trace('download.file',where=asNamespace('utils'),tracer=quote(stop('Unexpected runtime download')),print=FALSE)
failure<-tryCatch(cloudweaveR:::.cloudweaver_require_torch(),error=conditionMessage)
untrace('download.file',where=asNamespace('utils'))
stopifnot(is.character(failure),grepl('No download was started',failure,fixed=TRUE))
stopifnot(grepl(Sys.getenv('TORCH_HOME'),failure,fixed=TRUE),
 grepl('R torch package=',failure,fixed=TRUE),grepl('BEFORE loading',failure,fixed=TRUE))
Sys.setenv(CUDA='cpu');cloudweaveR:::.cloudweaver_configure_runtime()
stopifnot(Sys.getenv('CUDA')=='cpu')
cat('PASS: direct package load without a runtime, CUDA 13.3 selection, no download, explicit neural error and preserved CPU selection.\n')
