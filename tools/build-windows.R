# Run from the package root. Uses only R, Rtools, MSVC, CMake and optional NVCC.
args<-commandArgs(TRUE);cuda<-!('--cpu'%in%args)
if(.Platform$OS.type!='windows')stop('This build helper targets Windows; use CMake directly elsewhere')
if(!requireNamespace('processx',quietly=TRUE))stop('Install the R package processx for reliable Windows compiler process handling')
if(!requireNamespace('torch',quietly=TRUE)||!torch::torch_is_installed())stop('Install R torch and its official LibTorch/Lantern runtime first; see docs/windows.md')
cmake<-Sys.getenv('CMAKE');if(!nzchar(cmake))cmake<-Sys.which('cmake')
vswhere<-file.path(Sys.getenv('ProgramFiles(x86)'),'Microsoft Visual Studio','Installer','vswhere.exe')
if(!nzchar(cmake)&&file.exists(vswhere)){
 vs<-system2(vswhere,c('-latest','-products','*','-requires','Microsoft.VisualStudio.Component.VC.Tools.x86.x64','-property','installationPath'),stdout=TRUE)
 if(length(vs))cmake<-file.path(vs[1],'Common7','IDE','CommonExtensions','Microsoft','CMake','CMake','bin','cmake.exe')
}
if(!file.exists(cmake))stop('CMake not found. Install Visual Studio C++ Build Tools with CMake or set CMAKE to cmake.exe')
arch<-Sys.getenv('CLOUDWEAVER_CUDA_ARCHITECTURES',Sys.getenv('POINTNEXT_CUDA_ARCHITECTURES'))
if(cuda && !nzchar(arch))arch<-'75-real;80-real;86-real;89-real;90-real;100-real;103-real;120-real;75-virtual'
root<-normalizePath('.',winslash='/');runtime<-normalizePath(torch::torch_install_path(),winslash='/');include<-system.file('include',package='torch')
if(cuda&&!nzchar(Sys.which('nvcc')))stop('NVCC missing from PATH; install a compatible toolkit, then rerun proof/tests')
if(cuda) {
 targets<-strsplit(arch,';',fixed=TRUE)[[1]]
 if(!length(targets)||any(!grepl('^[0-9]+(-real|-virtual)?$',targets)))stop('Invalid CLOUDWEAVER_CUDA_ARCHITECTURES: use a semicolon-separated CMake target list')
 supported<-system2(Sys.which('nvcc'),'--list-gpu-code',stdout=TRUE,stderr=TRUE)
 missing<-setdiff(paste0('sm_',sub('-.*','',targets)),trimws(supported))
 if(length(missing))stop('Installed NVCC cannot compile distribution targets: ',paste(missing,collapse=', '),'. Install a toolkit supporting them or explicitly select a narrower CLOUDWEAVER_CUDA_ARCHITECTURES profile; do not claim omitted targets are supported.')
}
config<-c('-S',file.path(root,'native'),'-B',file.path(root,'native/build'),'-G','Visual Studio 17 2022','-A','x64',paste0('-DTORCH_ROOT=',runtime),paste0('-DR_TORCH_INCLUDE=',include),paste0('-DPN_CUDA=',if(cuda)'ON'else'OFF'))
if(cuda)config<-c(config,paste0('-DCMAKE_CUDA_ARCHITECTURES=',arch))
run_cmake<-function(args){result<-processx::run(cmake,args,error_on_status=FALSE,echo=TRUE);result$status}
if(run_cmake(config)!=0)stop('CMake configuration failed; inspect compiler/runtime prerequisites')
if(run_cmake(c('--build',file.path(root,'native/build'),'--config','Release','--parallel','2'))!=0)stop('MSVC/NVCC build failed')
if(cuda) {
 dll<-file.path(root,'native/build/Release/pointnext_native.dll')
 inspector<-file.path(dirname(Sys.which('nvcc')),'cuobjdump.exe')
 if(!file.exists(inspector))stop('cuobjdump missing: cannot verify architecture coverage')
 inspect<-function(flag){result<-processx::run(inspector,c(flag,dll),error_on_status=FALSE);if(result$status!=0)stop('CUDA binary inspection failed: ',result$stderr);strsplit(result$stdout,'\n',fixed=TRUE)[[1]]}
 elf<-inspect('--list-elf');ptx<-inspect('--list-ptx')
 codes<-function(lines)unique(unlist(regmatches(lines,gregexpr('sm_[0-9]+',lines))))
 real<-sub('sm_','',codes(elf));virtual<-sub('sm_','',codes(ptx))
 want_real<-sub('-.*','',targets[!grepl('-virtual$',targets)]);want_ptx<-sub('-.*','',targets[!grepl('-real$',targets)])
 if(!all(want_real%in%real)||!all(want_ptx%in%virtual))stop('Built DLL is missing requested cubin/PTX targets')
 build<-list(architectures=arch,cubin=real,ptx=virtual,cuda_runtime='static',binary_inspection=list(elf=elf,ptx=ptx),cmake=readLines(file.path(root,'native/build/cuda-build.txt')),sha256=digest::digest(file=dll,algo='sha256'))
 saveRDS(build,file.path(dirname(dll),'cuda-build.rds'));cat('Verified cubins: ',paste(real,collapse=', '),'; PTX: ',paste(virtual,collapse=', '),'\n',sep='')
}
cat('Set CLOUDWEAVER_NATIVE_DLL to: ',file.path(root,'native/build/Release/pointnext_native.dll'),'\n',sep='')
