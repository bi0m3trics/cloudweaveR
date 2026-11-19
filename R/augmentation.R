.augment_geometric <- function(xyz,features,schema,angle,scale) {
 rotation<-matrix(c(cos(angle),sin(angle),0,-sin(angle),cos(angle),0,0,0,1),3,3)
 xyz<-(xyz%*%t(rotation))*scale
 normal_channels<-match(c('Nx','Ny','Nz'),schema$names)
 if(any(!is.na(normal_channels)) && anyNA(normal_channels))stop('geometric augmentation requires all three normal channels')
 if(!anyNA(normal_channels)) {
  normals<-features[,normal_channels,drop=FALSE]%*%t(rotation)
  horizontal<-abs(normals[,3])<1e-12
  principal<-ifelse(abs(normals[,1])>=abs(normals[,2]),normals[,1],normals[,2])
  flip<-normals[,3]<0 | (horizontal & principal<0)
  normals[flip,]<--normals[flip,,drop=FALSE];features[,normal_channels]<-normals
 }
 height<-match('hag',schema$names);if(!is.na(height))features[,height]<-features[,height]*scale
 list(xyz=xyz,features=features)
}
.augmentation_spec <- function(augment) {
 if(is.logical(augment)&&length(augment)==1&&!is.na(augment))return(augment)
 if(!is.list(augment)||!identical(augment$mode,'rigid_scale'))stop('augment must be TRUE, FALSE or a rigid_scale list')
 if(is.null(augment$reflect))augment$reflect<-FALSE
 if(!is.logical(augment$yaw)||length(augment$yaw)!=1||is.na(augment$yaw)||!is.logical(augment$reflect)||length(augment$reflect)!=1||is.na(augment$reflect)||length(augment$scale)!=2||any(!is.finite(augment$scale))||any(augment$scale<=0)||augment$scale[2]<augment$scale[1])stop('invalid yaw/reflection/scale augmentation')
 augment
}
.seeded_order <- function(n,seed,epoch) {
 had<-exists('.Random.seed',.GlobalEnv);saved<-if(had)get('.Random.seed',.GlobalEnv)else NULL
 on.exit({if(had)assign('.Random.seed',saved,.GlobalEnv)else if(exists('.Random.seed',.GlobalEnv))rm('.Random.seed',envir=.GlobalEnv)})
 set.seed(as.integer((as.double(seed)+104729*epoch)%%2147483647));sample.int(n)
}
