# Configure the R session before torch is ever loaded. NAMESPACE intentionally
# does not import torch; neural module classes are created lazily on first use.
.cloudweaver_configure_runtime <- function() {
 selected <- Sys.getenv('CUDA')
 if(!nzchar(selected) || !selected %in% c('cpu','12.6','12.8','12.9')) {
  if(nzchar(selected))packageStartupMessage('cloudweaveR selects the supported R torch CUDA 12.8 runtime instead of ',selected,'.')
  Sys.setenv(CUDA='12.8')
 }
 # No implicit installation/download during package/workflow loading. Explicit
 # torch::install_torch() and the verified release installer remain available.
 Sys.setenv(TORCH_INSTALL='0',R_LIBS=paste(.libPaths(),collapse=.Platform$path.sep))
 if(.Platform$OS.type=='windows' && !nzchar(Sys.getenv('TORCH_HOME')) && Sys.getenv('CUDA')!='cpu') {
  bases<-unique(c(Sys.getenv('CLOUDWEAVER_INSTALL_ROOT'),
   file.path(Sys.getenv('LOCALAPPDATA'),'cloudweaveR'),
   file.path(Sys.getenv('LOCALAPPDATA'),'cloudweaverR')))
  bases<-bases[nzchar(bases)]
  shared<-unlist(lapply(bases,function(base)list.dirs(file.path(base,'shared','runtime'),recursive=FALSE,full.names=TRUE)),use.names=FALSE)
  versions<-unlist(lapply(bases,function(base)list.dirs(base,recursive=FALSE,full.names=TRUE)),use.names=FALSE)
  candidates<-unique(c(file.path(Sys.getenv('CLOUDWEAVER_HOME'),'torch-runtime'),
   .libPaths(),file.path(.libPaths(),'torch'),shared,file.path(versions,'torch-runtime')))
  matches<-vapply(candidates,function(path) {
   build<-file.path(path,'build-version')
   file.exists(build) && identical(trimws(readLines(build,n=1,warn=FALSE)),'2.8.0+cu128') &&
    all(file.exists(file.path(path,'lib',c('torch.dll','lantern.dll'))))
  },logical(1))
  if(any(matches))Sys.setenv(TORCH_HOME=normalizePath(candidates[which(matches)[1]],winslash='/',mustWork=TRUE))
 }
 invisible(NULL)
}

.onLoad <- function(libname,pkgname) .cloudweaver_configure_runtime()

.cloudweaver_require_torch <- function() {
 .cloudweaver_configure_runtime()
 if(!requireNamespace('torch',quietly=TRUE))stop('Install the R torch package first.',call.=FALSE)
 if(!torch::torch_is_installed())stop(
  'Torch runtime is missing or unusable. No download was started. ',
  'TORCH_HOME=',if(nzchar(Sys.getenv('TORCH_HOME')))Sys.getenv('TORCH_HOME')else '<unset>',
  '; torch runtime path=',torch::torch_install_path(),
  '; R torch package=',find.package('torch'),'. ',
  'Restart R, then set CUDA="12.8", TORCH_INSTALL="0" and TORCH_HOME to an existing matching LibTorch/Lantern root BEFORE loading torch or cloudweaveR. ',
  'A runtime outside the configured libraries/caches is not discovered automatically. TORCH_HOME is not the project folder or a CUDA toolkit. ',
  'Only if a matching runtime is absent, explicitly call torch::install_torch() or use the verified cloudweaveR runtime installer, then restart R.',call.=FALSE)
 invisible(TRUE)
}
