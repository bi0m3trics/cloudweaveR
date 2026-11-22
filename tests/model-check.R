if(nzchar(Sys.getenv('POINTNEXT_NATIVE_DLL')) && torch::torch_is_installed() && torch::cuda_is_available()) {
library(cloudweaverR);library(torch)
if(dir.exists('R'))for(f in c('backend','ops','model'))source(paste0('R/',f,'.R'))
cloudweaverR:::pointnext_native_load(Sys.getenv('POINTNEXT_NATIVE_DLL'));torch_manual_seed(13)
m<-cloudweaverR:::pointnext_s(3,classes=c('low','high'),device='cuda')
x<-torch_randn(c(2,256,3),device='cuda');f<-x$transpose(2,3)$contiguous()
y<-m(x,f);stopifnot(identical(y$size(),c(2L,2L,256L)));y$sum()$backward()
stopifnot(all(vapply(m$parameters,function(p)!is.null(p$grad)&&as.logical(p$grad$isfinite()$all()),logical(1))))
cat('Model forward/backward passed; parameters:',sum(vapply(m$parameters,function(p)p$numel(),numeric(1))),'\n')
# Compare an identical fresh state on both backends before ill-conditioned tiny-batch BN fitting.
m$eval();gpu<-with_no_grad({m(x,f)$cpu()});reference<-cloudweaverR:::pointnext_s(3,classes=c('low','high'),device='cpu');reference$load_state_dict(m$state_dict());reference$eval();cpu<-with_no_grad({reference(x$cpu(),f$cpu())})
cat('Fresh CPU/CUDA model max logit difference',as.numeric((gpu-cpu)$abs()$max()),'\n');stopifnot(torch_allclose(gpu,cpu,rtol=1e-3,atol=1e-4));rm(reference)
# Overfit a fixed, spatially simple labeled crop with the faithful width preset.
target<-(x[,,3]>0)$to(dtype=torch_long())+1L
opt<-optim_adamw(m$parameters,lr=.01,weight_decay=1e-4)
losses<-numeric(80)
for(i in seq_along(losses)){m$train();opt$zero_grad();logits<-m(x,f);loss<-nnf_cross_entropy(logits,target);loss$backward();nn_utils_clip_grad_norm_(m$parameters,10);opt$step();losses[i]<-as.numeric(loss$detach()$cpu());if(i%%10==0)cat(i,losses[i],'\n')}
m$eval(); pred<-with_no_grad({m(x,f)$argmax(dim=2)})
accuracy<-as.numeric(pred$eq(target)$to(dtype=torch_float())$mean()$cpu());cat('Tiny overfit accuracy',accuracy,'initial loss',losses[1],'final loss',tail(losses,1),'\n');stopifnot(accuracy>.95)

} else cat('SKIP: configured native CUDA backend required for this integration test\n')
