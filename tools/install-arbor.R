# Installs unmodified upstream source. No patch or namespace replacement.
install_arbor_github <- function(lib=.libPaths()[1],install_dependencies=TRUE,
                                archive=NULL,prepare_only=FALSE) {
  if('arbor'%in%loadedNamespaces())stop('Restart R before replacing a loaded Arbor package.')
  dir.create(lib,recursive=TRUE,showWarnings=FALSE)
  lib<-normalizePath(lib,winslash='/',mustWork=TRUE)
  if(install_dependencies) {
    deps<-c('Rcpp','data.table','lidR','rgl','sf')
    missing<-deps[!vapply(deps,requireNamespace,logical(1),quietly=TRUE)]
    if(length(missing))install.packages(missing,lib=lib,repos='https://cloud.r-project.org')
  }
  stage<-tempfile('cloudweaver-stock-arbor-');dir.create(stage)
  commit<-'a2b487f4a23236a42eec50cb6583a5eae15593ed'
  if(is.null(archive)) {
    archive<-file.path(stage,'upstream.tar.gz')
    download.file(paste0('https://github.com/r-lidar/arbor/archive/',commit,'.tar.gz'),archive,mode='wb')
  }
  entries<-untar(archive,list=TRUE)
  if(any(grepl('(^/|^[A-Za-z]:|(^|/)\\.\\.(/|$))',entries)))stop('Unsafe source archive paths.')
  untar(archive,exdir=stage)
  candidates<-list.dirs(stage,recursive=FALSE,full.names=TRUE)
  candidates<-candidates[file.exists(file.path(candidates,'DESCRIPTION'))]
  if(length(candidates)!=1L)stop('Expected one upstream Arbor source directory.')
  source<-candidates[[1L]]
  if(read.dcf(file.path(source,'DESCRIPTION'))[1,'Version']!='1.1.5')
    stop('This installer expects unmodified Arbor 1.1.5; review compatibility before updating the pin.')
  if(prepare_only)return(invisible(source))
  install.packages(source,lib=lib,repos=NULL,type='source')
  if(packageVersion('arbor',lib.loc=lib)!='1.1.5')stop('Arbor installation failed.')
  invisible(source)
}
if(sys.nframe()==0L)install_arbor_github()
