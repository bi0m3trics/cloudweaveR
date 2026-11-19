library(cloudweaverR)
reference<-function(x,q,side=rep(1,3),cell=.2,origin=c(0,0,0)) {
 d<-sweep(x,2,q);inside<-apply(abs(d)<=matrix(side/2,nrow(x),3,byrow=TRUE),1,all);d<-d[inside,,drop=FALSE];p<-x[inside,,drop=FALSE]
 keys<-apply(floor(sweep(p,2,origin)/cell),1,paste,collapse=',');counts<-table(keys)
 if(nrow(d)<3||length(counts)<3)return(rep(0,4))
 w<-1/as.numeric(counts[keys]);mu<-colSums(d*w)/sum(w);center<-sweep(d,2,mu);C<-crossprod(center,center*w)/sum(w)
 eig<-eigen(C,symmetric=TRUE);l<-pmax(0,eig$values);if(l[1]<=1e-14)return(rep(0,4))
 c((l[1]-l[2])/l[1],(l[2]-l[3])/l[1],l[3]/l[1],(l[1]-l[3])/l[1])
}
set.seed(51);x<-matrix(runif(6000,-1,1),ncol=3);q<-x[seq(1,2000,length.out=25),,drop=FALSE]
a<-pointnext_geometry_balanced(x,q,threads=2)
b<-t(apply(q,1,function(v)reference(x,v)))
stopifnot(max(abs(a[,1:4]-b))<1e-8,all(abs(a[,'Anisotropy']-a[,'Linearity']-a[,'Planarity'])<1e-8),all(abs(a[,'Anisotropy']+a[,'Sphericity']-a[,'GeometryValid'])<1e-8))
global<-c(500000,4000000,100);ag<-pointnext_geometry_balanced(sweep(x,2,global,'+'),sweep(q,2,global,'+'),origin=global,threads=1)
stopifnot(max(abs(ag[,1:4]-a[,1:4]))<1e-7)
plane<-as.matrix(expand.grid(x=seq(-.4,.4,.1),y=seq(-.4,.4,.1)));plane<-cbind(plane,Z=.2*plane[,1]+.1*plane[,2]);query<-matrix(0,1,3)
p<-pointnext_geometry_balanced(plane,query,threads=1);stopifnot(p[,'NormalValid']==1,abs(p[,'Sphericity'])<1e-10,abs(p[,'Anisotropy']-1)<1e-10)
keys<-apply(floor(plane/.2),1,paste,collapse=',');selected<-unique(keys)[seq(1,length(unique(keys)),by=3)]
over<-rbind(plane,plane[rep(which(keys%in%selected),20),,drop=FALSE]);po<-pointnext_geometry_balanced(over,query,threads=2)
stopifnot(max(abs(po[,1:7]-p[,1:7]))<1e-8)
thin<-plane[sample.int(nrow(plane),ceiling(.5*nrow(plane))),,drop=FALSE];pt<-pointnext_geometry_balanced(thin,query,threads=1)
stopifnot(pt[,'NormalValid']==1,abs(sum(pt[1,5:7]*p[1,5:7]))>1-1e-8)
line<-cbind(seq(-.4,.4,.1),0,0);l<-pointnext_geometry_balanced(line,query,threads=1);stopifnot(abs(l[,'Linearity']-1)<1e-10,l[,'NormalValid']==0)
zero<-pointnext_geometry_balanced(matrix(0,10,3),query,threads=1);stopifnot(zero[,'GeometryValid']==0,zero[,'OccupiedCells']==1,all(zero[,1:7]==0))
corners<-as.matrix(expand.grid(c(-.5,.5),c(-.5,.5),c(-.5,.5)));corner<-pointnext_geometry_balanced(corners,query,threads=1);stopifnot(corner[,'NeighborCount']==8,abs(corner[,'Sphericity']-1)<1e-10)
outside<-pointnext_geometry_balanced(x,matrix(100,1,3),threads=1);stopifnot(outside[,'NeighborCount']==0,all(outside[,1:7]==0))
for(bad in list(0,-1,NA,Inf))stopifnot(inherits(try(pointnext_geometry_balanced(x,neighborhood=bad),silent=TRUE),'try-error'))
schema<-pointnext_shape_schema();stopifnot(length(schema$names)==12L,length(schema$scale)==12L,identical(schema$geometry$method,'balanced_cube'))
cat('Balanced geometry R reference, global coordinates, inclusive cube boundaries, lines/planes/degeneracy, whole-cell oversampling invariance, thinning normal stability and 12-channel schema passed\n')
