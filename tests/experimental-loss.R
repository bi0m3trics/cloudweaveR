library(cloudweaverR);library(torch)
if (!torch_is_installed()) {
 cat('Torch/Lantern runtime unavailable; experimental loss test skipped\n')
 quit(save='no',status=0L)
}
objective<-getFromNamespace('.pointnext_objective','cloudweaverR');lovasz<-getFromNamespace('.pointnext_lovasz','cloudweaverR');ce<-getFromNamespace('.pointnext_loss','cloudweaverR')
reference<-function(p,y) {
 valid<-y>0;p<-p[valid,,drop=FALSE];y<-y[valid]
 mean(vapply(sort(unique(y)),function(cl){fg<-as.numeric(y==cl);err<-abs(fg-p[,cl]);o<-order(err,decreasing=TRUE);fg<-fg[o];j<-1-(sum(fg)-cumsum(fg))/(sum(fg)+cumsum(1-fg));sum(err[o]*c(j[1],diff(j)))},numeric(1)))
}
for(device in c('cpu',if(cuda_is_available())'cuda')) {
 x<-torch_tensor(array(c(.3,-.6,.1,-.9,.8,.2,.5,.1,-.4,.2,-.1,.7,.6,-.2,.4),c(1,3,5)),device=device,requires_grad=TRUE)
 y<-torch_tensor(matrix(c(1L,2L,3L,-100L,2L),1),dtype=torch_long(),device=device);w<-torch_tensor(c(1,2,3),device=device)
 expected<-reference(t(as.array(x$softmax(dim=2)$cpu())[1,,]),c(1,2,3,-100,2))
 value<-lovasz(x,y);stopifnot(abs(as.numeric(value$cpu())-expected)<1e-6);value$backward()
 analytical<-as.array(x$grad$cpu());stopifnot(all(analytical[,,4]==0),all(is.finite(analytical)))
 values<-as.array(x$detach()$cpu());eps<-1e-3;plus<-minus<-values;plus[1,2,2]<-plus[1,2,2]+eps;minus[1,2,2]<-minus[1,2,2]-eps
 numerical<-as.numeric((lovasz(torch_tensor(plus,device=device),y)-lovasz(torch_tensor(minus,device=device),y))$cpu())/(2*eps)
 stopifnot(abs(numerical-analytical[1,2,2])<3e-4)
 stopifnot(abs(as.numeric((objective(x,y,w,0,'focal',0)-ce(x,y,w,0))$cpu()))<1e-6)
 zero<-torch_zeros(c(1,2,2),device=device,requires_grad=TRUE);labels<-torch_tensor(matrix(1:2,1),dtype=torch_long(),device=device)
 stopifnot(abs(as.numeric(lovasz(zero,labels)$cpu())-.5)<1e-6,abs(as.numeric(objective(zero,labels,NULL,0,'focal',2)$cpu())-log(2)/4)<1e-6)
 for(kind in c('ce','ce_lovasz','focal')) {
  empty<-torch_full(c(1,2),-100L,dtype=torch_long(),device=device);z<-torch_zeros(c(1,2,2),device=device,requires_grad=TRUE)
  l<-objective(z,empty,NULL,0,kind);l$backward();stopifnot(as.numeric(l$cpu())==0,all(as.array(z$grad$cpu())==0))
 }
}
cat('Lovasz independent values/finite-difference gradients; focal CE equivalence and ignored labels passed\n')
