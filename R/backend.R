.cloudweaver_native_path <- function() {
 path<-Sys.getenv('CLOUDWEAVER_NATIVE_DLL')
 if(!nzchar(path))path<-Sys.getenv('POINTNEXT_NATIVE_DLL')
 if(!nzchar(path))path<-system.file('native','win-x64','pointnext_native.dll',package='cloudweaveR')
 path
}
pointnext_native_load <- function(path = NULL) {
 .cloudweaver_require_torch()
 if(is.null(path))path<-.cloudweaver_native_path()
 if (!nzchar(path) || !file.exists(path)) stop('Native backend missing: build native/CMakeLists.txt or install a matching Windows binary bundle; set CLOUDWEAVER_NATIVE_DLL to the resulting DLL')
 manifest<-file.path(dirname(path),'runtime.rds')
 if(file.exists(manifest)) {
  expected<-readRDS(manifest);runtime<-trimws(readLines(file.path(torch::torch_install_path(),'build-version'),warn=FALSE))
  if(!identical(expected$torch,as.character(utils::packageVersion('torch')))||!identical(expected$libtorch,runtime))stop('Bundled backend runtime mismatch: install the matching R torch/LibTorch stack or rebuild the native backend')
  if(!identical(expected$sha256,digest::digest(file=path,algo='sha256')))stop('Bundled native DLL checksum mismatch')
 }
 lib <- file.path(torch::torch_install_path(),'lib')
 if(.Platform$OS.type=='windows') Sys.setenv(PATH=paste(normalizePath(lib,winslash='/'),Sys.getenv('PATH'),sep=';'))
 .Call('pn_load', normalizePath(path, winslash='/'), PACKAGE='cloudweaveR')
 .cloudweaver_backend_state$path<-normalizePath(path,winslash='/')
 invisible(TRUE)
}
.cloudweaver_backend_state<-new.env(parent=emptyenv())
.cloudweaver_backend_manifest<-function() {
 path<-if(!is.null(.cloudweaver_backend_state$path)).cloudweaver_backend_state$path else .cloudweaver_native_path()
 manifest<-file.path(dirname(path),'runtime.rds')
 if(file.exists(manifest))readRDS(manifest)else NULL
}
# This is a code-coverage classification, not a promise of driver/LibTorch support.
.cloudweaver_cuda_coverage<-function(capability,cubin,ptx) {
 capability<-as.integer(capability);cubin<-as.integer(cubin);ptx<-as.integer(ptx)
 if(capability%in%cubin)return('native cubin')
 if(capability<100L&&any(cubin%/%10L==capability%/%10L & cubin<=capability))return('compatible cubin')
 if(any(ptx<=capability))return('PTX JIT; driver compiler required')
 'not compiled'
}
pointnext_gpu_check<-function(device='cuda') {
 if(!grepl('^cuda(:[0-9]+)?$',as.character(device)))stop('device must be cuda or cuda:<index>')
 manifest<-.cloudweaver_backend_manifest()
 result<-tryCatch({
  if(!torch::cuda_is_available())stop('R torch cannot allocate CUDA tensors; check its official runtime and NVIDIA driver')
  x<-torch::torch_empty(1,device=device);properties<-as.integer(as.array(.pn(7L,x)))
  capability<-10L*properties[1]+properties[2];build<-manifest$cuda_build
  coverage<-if(is.null(build))'unrecorded; kernel execution checked below'else .cloudweaver_cuda_coverage(capability,build$cubin,build$ptx)
  if(coverage=='not compiled')stop('GPU compute capability ',capability,' is missing from the backend; install a matching architecture bundle')
  proof<-pointnext_proof(device)
  xyz<-torch::torch_randn(c(1,32,3),device=device);idx<-pointnext_fps(xyz,8L);q<-pointnext_group(xyz$transpose(2,3)$contiguous(),idx)$squeeze(4)$transpose(2,3)$contiguous()
  stopifnot(all(as.array(pointnext_knn(xyz,q,3L))>0),all(as.array(pointnext_ball_query(xyz,q,3,8L))>=0))
  conv<-torch::nn_conv1d(3,4,1)$to(device=device);features<-torch::torch_randn(c(1,3,32),device=device,requires_grad=TRUE)
  conv(features)$square()$mean()$backward();torch::cuda_synchronize()
  stopifnot(all(is.finite(as.array(features$grad))))
  list(device=device,compute_capability=paste(properties[1],properties[2],sep='.'),kernel_coverage=coverage,cuda_runtime=properties[3],cuda_driver_api=properties[4],proof=proof,point_operations=TRUE,convolution_backward=TRUE,manifest=manifest)
 },error=function(e)stop('cloudweaveR GPU check failed: ',conditionMessage(e),'\nUse pointnext_backend_info() for the installed runtime and compiled targets. Install a compatible NVIDIA driver and the matching R torch/LibTorch stack; do not copy arbitrary CUDA DLLs. CPU prediction remains available with device="cpu".',call.=FALSE))
 result
}
.pn <- function(op,a,b=a,c=a,d=a,k=0L,r=0) .Call('pn_call',as.integer(op),a,b,c,d,as.integer(k),as.double(r),PACKAGE='cloudweaveR')
pointnext_proof <- function(device='cuda') {
 x <- torch::torch_randn(c(2,17),device=device,requires_grad=TRUE)
 y <- .pn(0L,x); y$sum()$backward()
 stopifnot(torch::torch_allclose(y,x*2),torch::torch_allclose(x$grad,torch::torch_full_like(x,2)),identical(y$device$type,x$device$type))
 if(device!='cpu') {
  z<-.pn(6L,x);stopifnot(torch::torch_allclose(z,x*2));x$grad<-NULL;z$sum()$backward();stopifnot(torch::torch_allclose(x$grad,torch::torch_full_like(x,2)))
 }
 list(device=as.character(x$device),forward=TRUE,gradient=TRUE,nondefault_stream=if(device=='cpu')NA else TRUE)
}
pointnext_backend_info <- function() {
 version<-function(command,args) {
  exe<-Sys.which(command);if(!nzchar(exe))return('not found')
  tryCatch(system2(exe,args,stdout=TRUE,stderr=TRUE),error=function(e)conditionMessage(e))
 }
 list(R=R.version.string,platform=Sys.info()[c('sysname','release','version','machine')],torch=as.character(utils::packageVersion('torch')),libtorch=tryCatch(readLines(file.path(torch::torch_install_path(),'build-version'),warn=FALSE),error=function(e)'see runtime build-version'),installed=torch::torch_is_installed(),cuda=tryCatch(torch::cuda_is_available(),error=function(e)conditionMessage(e)),runtime=tryCatch(torch::torch_install_path(),error=function(e)conditionMessage(e)),nvcc=version('nvcc','--version'),gpu=version('nvidia-smi',c('--query-gpu=name,compute_cap,memory.total,driver_version','--format=csv,noheader')),native_dll=if(!is.null(.cloudweaver_backend_state$path)).cloudweaver_backend_state$path else .cloudweaver_native_path(),native_manifest=.cloudweaver_backend_manifest(),architecture='PointNeXt-S S3DIS; OpenPoints db31e0d')
}
