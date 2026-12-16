.conv1 <- function(a,b) torch::nn_sequential(torch::nn_conv1d(a,b,1,bias=FALSE),torch::nn_batch_norm1d(b),torch::nn_relu())
.cloudweaver_model_types <- local({
 types <- NULL
 function() {
  .cloudweaver_require_torch()
  if(!is.null(types))return(types)
  sa <- torch::nn_module('PointNeXtSA',
 initialize=function(cin,cout,radius,neighbors) {
  self$radius<-radius; self$neighbors<-neighbors
  self$local<-torch::nn_sequential(torch::nn_conv2d(cin+3,cout/2,1,bias=FALSE),torch::nn_batch_norm2d(cout/2),torch::nn_relu(),torch::nn_conv2d(cout/2,cout,1,bias=FALSE),torch::nn_batch_norm2d(cout))
  self$skip<-torch::nn_conv1d(cin,cout,1,bias=TRUE)
 },
 forward=function(p,f) {
  m<-as.integer(p$size(2)%/%4)
  idx<-pointnext_fps(p,m)
  np<-pointnext_group(p$transpose(2,3)$contiguous(),idx)$squeeze(4)$transpose(2,3)$contiguous()
  ni<-pointnext_ball_query(p,np,self$radius,self$neighbors)
  dp<-(pointnext_group(p$transpose(2,3)$contiguous(),ni)-np$transpose(2,3)$unsqueeze(4))/self$radius
  local<-torch::torch_cat(list(dp,pointnext_group(f,ni)),dim=2)
  pooled<-self$local(local)$max(dim=4)[[1]]
  center<-pointnext_group(f,idx)$squeeze(4)
  list(p=np,f=torch::nnf_relu(pooled+self$skip(center)))
 })
  fp <- torch::nn_module('PointNeXtFP',
 initialize=function(cin,cout) {self$mlp<-torch::nn_sequential(.conv1(cin,cout),.conv1(cout,cout))},
 forward=function(p,f,coarse_p,coarse_f) self$mlp(torch::torch_cat(list(f,pointnext_interpolate(coarse_f,coarse_p,p)),dim=2)))
  model <- torch::nn_module('PointNeXtS',
 initialize=function(config) {
  self$config<-config;w<-config$width*2^(0:4)
  self$stem<-torch::nn_conv1d(config$in_channels,w[1],1,bias=TRUE)
  radius_scaling<-if(is.null(config$radius_scaling))2 else config$radius_scaling
  self$encoder<-torch::nn_module_list(lapply(1:4,function(i).sa(w[i],w[i+1],config$radius*radius_scaling^(i-1),config$neighbors)))
  self$decoder<-torch::nn_module_list(lapply(1:4,function(i).fp(w[i]+w[i+1],w[i])))
  self$head<-torch::nn_sequential(.conv1(w[1],w[1]),torch::nn_dropout(config$dropout),torch::nn_conv1d(w[1],length(config$classes),1,bias=TRUE))
 },
 forward=function(xyz,features) {
  if(length(xyz$size())!=3 || xyz$size(3)!=3 || xyz$size(2)<256) stop('xyz must be B,N,3 with N>=256')
  if(features$size(2)!=self$config$in_channels || features$size(3)!=xyz$size(2)) stop('feature schema mismatch')
  p<-list(xyz$detach()$contiguous());f<-list(self$stem(features))
  for(i in 1:4){v<-self$encoder[[i]](p[[i]],f[[i]]);p[[i+1]]<-v$p;f[[i+1]]<-v$f}
  z<-f[[5]]
  for(i in 4:1)z<-self$decoder[[i]](p[[i]],f[[i]],p[[i+1]],z)
  self$head(z)
 })
  types <<- list(sa=sa,fp=fp,model=model)
  types
 }
})
.sa <- function(...) .cloudweaver_model_types()$sa(...)
.fp <- function(...) .cloudweaver_model_types()$fp(...)
.model <- function(...) .cloudweaver_model_types()$model(...)
pointnext_s <- function(in_channels=4L,classes=seq_len(13),device='cpu',width=32L,radius=.1,neighbors=32L,dropout=.5,feature_schema=NULL,radius_scaling=2) {
 if(length(classes)<2 || anyDuplicated(classes) || anyNA(classes))stop('classes must contain unique nonmissing labels')
 if(length(radius_scaling)!=1||!is.finite(radius_scaling)||radius_scaling<=0)stop('radius_scaling must be positive')
 if(in_channels<1 || width<2 || width%%2 || radius<=0 || neighbors<1 || dropout<0 || dropout>=1) stop('invalid model configuration')
 if(is.null(feature_schema))feature_schema<-list(names=paste0('feature',seq_len(in_channels)),center=rep(0,in_channels),scale=rep(1,in_channels),units=rep('unspecified',in_channels),missing='error')
 if(!identical(feature_schema$missing,'error'))stop('only missing=error is supported')
 if(length(feature_schema$names)!=in_channels || length(feature_schema$center)!=in_channels || length(feature_schema$scale)!=in_channels || any(feature_schema$scale<=0))stop('invalid feature schema')
 cfg<-list(preset='pointnext-s-s3dis',version=1L,in_channels=as.integer(in_channels),classes=classes,width=as.integer(width),radius=radius,radius_scaling=radius_scaling,neighbors=as.integer(neighbors),dropout=dropout,feature_schema=feature_schema,reference='db31e0d94ede35bc672ef06d1b6e4073a9c269d5')
 model<-.model(cfg);model$to(device=device);model
}
