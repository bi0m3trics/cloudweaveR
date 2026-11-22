library(cloudweaverR)
reference<-function(x,h,origin) {
 key<-apply(floor(sweep(x,2,origin,'-')/h),1,paste,collapse=',')
 groups<-split(seq_len(nrow(x)),key)
 ids<-unname(sort(vapply(groups,function(i){q<-sweep(x[i,,drop=FALSE],2,origin,'-')/h;d<-rowSums((q-floor(q)-.5)^2);i[which.min(d)]},integer(1))))
 list(representative=ids,map=match(key,key[ids]))
}
set.seed(42)
for(h in c(.14,1,3)) {
 x<-rbind(matrix(runif(3000,-2,2),ncol=3),c(0,0,0),c(-h,0,h),c(0,0,0))
 for(origin in list(c(0,0,0),c(500000,4000000,-20))) {
  y<-sweep(x,2,origin,'+');a<-cloudweaverR:::cloudweaver_voxel_sample(y,h,origin);b<-reference(y,h,origin)
  stopifnot(identical(a$representative,b$representative),identical(a$map,b$map),sum(a$counts)==nrow(x),identical(a$counts,tabulate(a$map,length(a$representative))),a$max_distance<=sqrt(3)*h+1e-8)
 }
}
ties<-cloudweaverR:::cloudweaver_voxel_sample(rbind(c(.25,.5,.5),c(.75,.5,.5),c(.25,.5,.5)),1)
stopifnot(identical(ties$representative,1L),all(ties$map==1L),ties$counts==3L)
for(bad in list(0,-1,NA,Inf,c(1,2)))stopifnot(inherits(try(cloudweaverR:::cloudweaver_voxel_sample(matrix(0,1,3),bad),silent=TRUE),'try-error'))
stopifnot(inherits(try(cloudweaverR:::cloudweaver_voxel_sample(matrix(NA_real_,1,3)),silent=TRUE),'try-error'))
cat('Voxel reference, boundaries, duplicates, global coordinates, tie order, mapping coverage and invalid inputs passed\n')
