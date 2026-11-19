# Inspect the tested backend independently of the builder's GPU.
stopifnot(file.exists('DESCRIPTION'))
dll<-'inst/native/win-x64/pointnext_native.dll'
nvcc<-Sys.which('nvcc');if(!nzchar(nvcc))stop('CUDA inspection tools missing')
inspector<-file.path(dirname(nvcc),'cuobjdump.exe')
inspect<-function(flag)processx::run(inspector,c(flag,normalizePath(dll,winslash='/')))$stdout
elf<-inspect('--list-elf');ptx<-inspect('--list-ptx')
codes<-function(x)unique(sub('sm_','',unlist(regmatches(x,gregexpr('sm_[0-9]+',x)))))
cubin<-codes(elf);virtual<-codes(ptx)
stopifnot(all(c('75','80','86','89','90','100','103','120')%in%cubin),'75'%in%virtual)
sha<-digest::digest(file=dll,algo='sha256')
manifest<-list(format='cloudweaverR-native-v1',package=read.dcf('DESCRIPTION')[1,'Version'],
 torch=as.character(packageVersion('torch')),
 libtorch=trimws(readLines(file.path(torch::torch_install_path(),'build-version'))),
 sha256=sha,architectures=paste(c(paste0(cubin,'-real'),paste0(virtual,'-virtual')),collapse=';'),
 cuda_build=list(cubin=cubin,ptx=virtual,sha256=sha,binary_inspection=list(elf=elf,ptx=ptx)),
 provenance='Previously tested native backend, inspected and checksum-bound for this release; forest KNN optimization is compiled into the R package DLL.')
saveRDS(manifest,'inst/native/win-x64/runtime.rds');print(manifest)
