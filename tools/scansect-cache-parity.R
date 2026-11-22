# Replay an immutable ScanSect cache and crop plan. The plan stores 1-based
# int32 indices and float32 crop means computed by ScanSect/NumPy. This avoids
# changing terrain, voxel membership, geometric features, kNN ties, or centering.
cloudweaver_predict_scansect_cache <- function(model,plan_dir,batch_size=8L,output=NULL) {
 manifest<-jsonlite::read_json(file.path(plan_dir,'manifest.json'),simplifyVector=TRUE)
 manifest$cache<-gsub('\\\\','/',manifest$cache)
 if(!identical(manifest$version,1L)||manifest$point_budget<256||manifest$crops<1)stop('Invalid ScanSect replay manifest')
 schema<-.cloudweaver_model_schema(model)
 if(!identical(schema$names,c('X','Y','Z','hag','Verticality','Linearity','Anisotropy'))||!identical(as.integer(model$config$classes),0:6)||any(schema$center!=0)||any(schema$scale!=1))stop('ScanSect replay requires the unscaled unified seven-class eigen7 schema')
 if(length(batch_size)!=1||!is.finite(batch_size)||batch_size<1||batch_size!=as.integer(batch_size))stop('batch_size must be a positive integer')
 if(!is.null(output)&&file.exists(output))stop('Replay output already exists')
 verify<-function(root,files)for(name in names(files))if(!identical(digest::digest(file=file.path(root,name),algo='sha256'),files[[name]]))stop('ScanSect replay checksum mismatch: ',name)
 verify(manifest$cache,manifest$files);verify(plan_dir,manifest$plan_files)
 xyz<-.cloudweaver_read_npy(file.path(manifest$cache,'xyz.npy'))
 hag<-.cloudweaver_read_npy(file.path(manifest$cache,'hag.npy'))
 eigen<-.cloudweaver_read_npy(file.path(manifest$cache,'eigenfeatures.npy'))
 n<-nrow(xyz);budget<-as.integer(manifest$point_budget)
 if(n!=manifest$points||ncol(xyz)!=3||length(hag)!=n||!identical(dim(eigen),c(n,3L))||any(!is.finite(xyz))||any(!is.finite(hag))||any(!is.finite(eigen)))stop('Invalid ScanSect cache arrays')
 if(file.info(file.path(plan_dir,'indices.i32'))$size!=manifest$crops*budget*4||file.info(file.path(plan_dir,'means.f32'))$size!=manifest$crops*12)stop('Truncated ScanSect crop plan')
 indices<-file(file.path(plan_dir,'indices.i32'),'rb');on.exit(close(indices),add=TRUE)
 means<-file(file.path(plan_dir,'means.f32'),'rb');on.exit(close(means),add=TRUE)
 accumulator<-.Call('pn_scansect_acc_init',as.double(n),7L,PACKAGE='cloudweaverR')
 for(start in seq.int(1L,manifest$crops,by=batch_size)) {
  size<-min(batch_size,manifest$crops-start+1L);queue<-ids<-vector('list',size)
  for(j in seq_len(size)) {
   id<-readBin(indices,'integer',budget,size=4L,endian='little')
   center<-readBin(means,'numeric',3L,size=4L,endian='little')
   if(anyNA(id)||any(id<1L|id>n)||any(!is.finite(center)))stop('Invalid ScanSect crop plan values')
   pos<-sweep(xyz[id,,drop=FALSE],2,center,'-')
   queue[[j]]<-list(xyz=pos,features=cbind(pos,hag[id],eigen[id,,drop=FALSE]),centered=TRUE);ids[[j]]<-id
  }
  probabilities<-.predict_batch(model,queue)
  for(j in seq_len(size)).Call('pn_scansect_acc_add',accumulator,ids[[j]],probabilities[[j]],PACKAGE='cloudweaverR')
  done<-start+size-1L
  if(done%%500L<batch_size||done==manifest$crops)message('ScanSect exact replay: ',done,' / ',manifest$crops)
 }
 result<-.Call('pn_scansect_acc_finish',accumulator,4L,PACKAGE='cloudweaverR')
 if(result$minimum_votes<1)stop('Replay has uncovered voxels')
 result$manifest<-manifest;result$model_signature<-.model_signature(model)
 if(!is.null(output)).atomic_rds(result,output)
 result
}

# Resolve the package-private parity and tensor helpers when this file is sourced.
environment(cloudweaver_predict_scansect_cache) <- asNamespace("cloudweaverR")
