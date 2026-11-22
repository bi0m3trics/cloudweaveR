library(cloudweaverR)
coverage<-getFromNamespace('.cloudweaver_cuda_coverage','cloudweaverR')
real<-c(75,80,86,89,90,100,103,120)
stopifnot(all(vapply(real,function(x)coverage(x,real,75)=='native cubin',logical(1))),
 coverage(87,real,integer())=='compatible cubin',
 coverage(121,real,75)=='PTX JIT; driver compiler required',
 coverage(70,real,75)=='not compiled',coverage(100,90,integer())=='not compiled',
 inherits(try(cloudweaverR:::pointnext_gpu_check('cpu'),silent=TRUE),'try-error'))
if(identical(Sys.getenv('CLOUDWEAVER_TEST_CUDA'),'true')) {
 cloudweaverR:::pointnext_native_load();result<-cloudweaverR:::pointnext_gpu_check('cuda');stopifnot(result$point_operations,result$convolution_backward)
 print(result[c('compute_capability','kernel_coverage','cuda_runtime','cuda_driver_api')])
}
