library(cloudweaverR);library(torch)
if (!torch_is_installed()) {
 cat('Torch/Lantern runtime unavailable; loss test skipped\n')
 quit(save='no',status=0L)
}
lossfun<-getFromNamespace('.pointnext_loss','cloudweaverR')
for(device in c('cpu',if(cuda_is_available())'cuda')) {
 x<-torch_zeros(c(1,2,3),device=device,requires_grad=TRUE)
 target<-torch_tensor(matrix(c(-100L,1L,2L),nrow=1),dtype=torch_long(),device=device)
 loss<-lossfun(x,target,torch_tensor(c(1,2),device=device),0)
 stopifnot(abs(as.numeric(loss$cpu())-log(2))<1e-6);loss$backward()
 gradient<-as.array(x$grad$cpu());stopifnot(all(gradient[,,1]==0),any(gradient[,,2]!=0),any(gradient[,,3]!=0))
 y<-torch_zeros(c(1,2,1),device=device);label<-torch_ones(c(1,1),dtype=torch_long(),device=device)
 stopifnot(abs(as.numeric(lossfun(y,label,torch_tensor(c(1,2),device=device),.2)$cpu())-1.1*log(2))<1e-6)
}
cat('Ignored-label sentinel, weighted first-class gradient and smoothing checks passed\n')
