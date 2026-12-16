.pointnext_lovasz <- function(logits,target) {
 k<-logits$size(2)
 p<-logits$softmax(dim=2)$permute(c(1,3,2))$reshape(c(-1,k))
 y<-target$reshape(c(-1));valid<-y$gt(0)
 if(!as.logical(valid$any()))return(logits$sum()*0)
 p<-p$masked_select(valid$unsqueeze(2)$expand_as(p))$reshape(c(-1,k));y<-y$masked_select(valid)
 losses<-list();n<-y$numel()
 for(cl in seq_len(k)) {
  fg<-y$eq(cl)$to(dtype=logits$dtype);gts<-fg$sum()
  if(!as.logical(gts$gt(0)))next
  errors<-(fg-p[,cl])$abs()
  # Sort only the detached ordering: R torch adjusts returned indices in place,
  # which invalidates SortBackward's saved indices on the tested torch build.
  order<-torch::torch_sort(errors$detach(),descending=TRUE)[[2]]
  sorted_errors<-errors$index_select(1,order$clone())
  foreground<-fg$index_select(1,order$clone())
  intersection<-gts-foreground$cumsum(1)
  union<-gts+(1-foreground)$cumsum(1)
  jaccard<-1-intersection/union
  gradient<-if(n==1)jaccard else torch::torch_cat(list(jaccard[1]$reshape(c(1)),jaccard[2:n]-jaccard[1:(n-1)]))
  losses[[length(losses)+1L]]<-(sorted_errors*gradient)$sum()
 }
 torch::torch_stack(losses)$mean()
}
.pointnext_objective <- function(logits,target,weights=NULL,label_smoothing=.2,loss='ce',focal_gamma=2,lovasz_weight=1) {
 if(loss=='ce')return(.pointnext_loss(logits,target,weights,label_smoothing))
 if(loss=='ce_lovasz')return(.pointnext_loss(logits,target,weights,label_smoothing)+lovasz_weight*.pointnext_lovasz(logits,target))
 if(loss!='focal')stop('unknown loss')
 hard<-torch::nnf_cross_entropy(logits,target,ignore_index=-100L,reduction='none')
 valid<-target$gt(0)$to(dtype=logits$dtype)
 w<-if(is.null(weights))torch::torch_ones_like(hard)else weights$index_select(1,target$clamp_min(1L)$to(dtype=torch::torch_long())$reshape(c(-1)))$view(target$size())
 (((1-(-hard)$exp())$pow(focal_gamma))*hard*w*valid)$sum()/(w*valid)$sum()$clamp_min(1e-12)
}
