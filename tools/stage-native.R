# After tools/build-windows.R, stage the verified native DLL for package building.
backend_dll<-'native/build/Release/pointnext_native.dll'
build<-'native/build/Release/cuda-build.rds'
stopifnot(file.exists(backend_dll),file.exists(build))
record<-readRDS(build)
stopifnot(identical(record$sha256,digest::digest(file=backend_dll,algo='sha256')))
destination<-'inst/native/win-x64';dir.create(destination,recursive=TRUE,showWarnings=FALSE)
stopifnot(file.copy(backend_dll,destination,overwrite=TRUE))
source('tools/record-runtime.R')
