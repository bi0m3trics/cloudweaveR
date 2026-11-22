if(nzchar(Sys.getenv('POINTNEXT_NATIVE_DLL')) && torch::torch_is_installed() && torch::cuda_is_available()) {
library(cloudweaverR)
library(torch)
if(dir.exists('R')){source('R/backend.R'); source('R/ops.R')}
cloudweaverR:::pointnext_native_load(Sys.getenv('POINTNEXT_NATIVE_DLL'))
set.seed(7); torch_manual_seed(7)
p <- torch_randn(c(2,33,3)); q <- torch_randn(c(2,11,3)); lens <- c(33,21); qlens <- c(11,7)
for(op in c('fps','ball','knn')) {
 run <- function(dev) {x<-p$to(device=dev);y<-q$to(device=dev);switch(op,fps=cloudweaverR:::pointnext_fps(x,12,lens),ball=cloudweaverR:::pointnext_ball_query(x,y,1.2,5,lens,qlens),knn=cloudweaverR:::pointnext_knn(x,y,3,lens,qlens))$cpu()}
 stopifnot(torch_equal(run('cpu'),run('cuda')))
}
x <- torch_tensor(array(c(0,1,2,0,0,0,0,0,0),c(1,3,3)))
y <- x[,1:1,,drop=FALSE]$contiguous()
stopifnot(as.logical(cloudweaverR:::pointnext_ball_query(x,y,1,3)$eq(1)$all()))
stopifnot(identical(as.integer(cloudweaverR:::pointnext_ball_query(x,y,3,4)),c(1L,2L,3L,1L)))
stopifnot(identical(as.integer(cloudweaverR:::pointnext_fps(x,3)),c(1L,3L,2L)))
empty <- cloudweaverR:::pointnext_ball_query(x,y+100,1,3)
stopifnot(as.logical(empty$eq(0)$all()))
stopifnot(as.logical(cloudweaverR:::pointnext_fps(x,4,c(0))$eq(0)$all()))
for(dev in c('cpu','cuda')) {
 f <- torch_tensor(array(c(1,2,3),c(1,1,3)),device=dev,requires_grad=TRUE)
 ix <- torch_tensor(array(c(1,1,0),c(1,1,3)),dtype=torch_long(),device=dev)
 g <- cloudweaverR:::pointnext_group(f,ix);g$sum()$backward()
 stopifnot(torch_allclose(f$grad$cpu(),torch_tensor(array(c(2,0,0),c(1,1,3)))))
 # Finite difference, repeated indices.
 h <- 1e-3; actual <- as.numeric(f$grad$cpu()[1,1,1])
 plus<-f$detach()$clone();minus<-f$detach()$clone();plus[1,1,1]<-plus[1,1,1]+h;minus[1,1,1]<-minus[1,1,1]-h
 numerical <- as.numeric((cloudweaverR:::pointnext_group(plus,ix)$sum()-cloudweaverR:::pointnext_group(minus,ix)$sum())$cpu())/(2*h)
 stopifnot(abs(actual-numerical)<1e-3)
 a<-torch_randn(c(1,8,3),device=dev);b<-a[,1:4,,drop=FALSE]$contiguous();f<-torch_randn(c(1,2,8),device=dev,requires_grad=TRUE)
 z<-cloudweaverR:::pointnext_interpolate(f,a,b);z$sum()$backward();stopifnot(as.logical(f$grad$isfinite()$all()),max(abs(as.array((z-f[,,1:4,drop=FALSE])$cpu())))<1e-5)
}
# Duplicate/coincident point ties and batch isolation.
z <- torch_zeros(c(2,5,3)); stopifnot(torch_equal(cloudweaverR:::pointnext_fps(z,4),torch_ones(c(2,4),dtype=torch_long())))
stopifnot(inherits(try(cloudweaverR:::pointnext_group(torch_zeros(c(1,2,3)),torch_full(c(1,1,1),99,dtype=torch_long())),silent=TRUE),'try-error'))
cat('CPU/CUDA operations, padding, isolation, coincidence and gradient checks passed\n')

} else cat('SKIP: configured native CUDA backend required for this integration test\n')
