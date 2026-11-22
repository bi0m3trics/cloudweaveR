# Run in a fresh R process after installing cloudweaverR. No model/GPU required.
library(cloudweaverR)
args<-commandArgs(trailingOnly=TRUE)
n<-if(length(args))as.integer(args[1])else 1000000L
output<-if(length(args)>1)args[2]else paste0('voxel-',n,'.rds')
set.seed(2026)
xyz<-matrix(runif(3*n,0,50),ncol=3)
invisible(cloudweaverR:::cloudweaver_voxel_sample(xyz[1:1000,],.14))
gc();before<-.Call('pn_memory',PACKAGE='cloudweaverR')
t<-system.time(result<-cloudweaverR:::cloudweaver_voxel_sample(xyz,.14))
after<-.Call('pn_memory',PACKAGE='cloudweaverR')
stopifnot(length(result$map)==n,sum(result$counts)==n,all(result$map>=1L),all(result$map<=length(result$representative)),result$max_distance<=sqrt(3)*.14+1e-8)
report<-list(points=n,representatives=length(result$representative),voxel_size=.14,elapsed=unname(t[['elapsed']]),before=before,after=after,xyz_bytes=as.numeric(object.size(xyz)),output_bytes=as.numeric(object.size(result)),R=R.version.string,platform=R.version$platform,package=as.character(packageVersion('cloudweaverR')),method='Synthetic uniform XYZ in 50m cube; allocation/input generation excluded; 1000-point warmup; CPU native sampler and output allocations timed; memory is process working set and lifetime peak, not allocator-only sampler memory')
saveRDS(report,output);print(report)
