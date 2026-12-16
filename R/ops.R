# Public indices are 1-based; 0 means absent. Native indices are 0-based/-1.
.lengths <- function(x,lengths=NULL) {
 if(is.null(lengths)) torch::torch_full(c(x$size(1)),x$size(2),dtype=torch::torch_long(),device=x$device)
 else if(inherits(lengths,'torch_tensor')) lengths$to(device=x$device,dtype=torch::torch_long())$contiguous()
 else torch::torch_tensor(lengths,dtype=torch::torch_long(),device=x$device)
}
pointnext_fps <- function(x,n,lengths=NULL) .pn(1L,x,.lengths(x,lengths),k=n)+1L
pointnext_ball_query <- function(x,q,radius,k=32L,lengths=NULL,query_lengths=NULL) .pn(2L,x,q,.lengths(x,lengths),.lengths(q,query_lengths),k=k,r=radius)+1L
pointnext_knn <- function(x,q,k=3L,lengths=NULL,query_lengths=NULL) .pn(3L,x,q,.lengths(x,lengths),.lengths(q,query_lengths),k=k)+1L
pointnext_group <- function(features,indices) {
 if(length(indices$size())==2) indices <- indices$unsqueeze(3)
 .pn(4L,features$contiguous(),(indices-1L)$contiguous())
}
pointnext_interpolate <- function(features,xyz,query,lengths=NULL,query_lengths=NULL) {
 idx <- pointnext_knn(xyz,query,3L,lengths,query_lengths)
 dp <- pointnext_group(xyz$transpose(2,3)$contiguous(),idx)-query$transpose(2,3)$unsqueeze(4)
 distance <- dp$pow(2)$sum(dim=2)$sqrt()$detach()
 w <- (1/(distance+1e-8))*idx$gt(0)$to(dtype=features$dtype)
 w <- w / w$sum(dim=3,keepdim=TRUE)$clamp_min(1e-30)
 (pointnext_group(features,idx)*w$unsqueeze(2))$sum(dim=4)
}
