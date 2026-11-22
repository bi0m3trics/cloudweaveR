library(cloudweaverR)
ns<-asNamespace('cloudweaverR');write_records<-get('.write_records',ns);read_records<-get('.read_records',ns)
set.seed(123);folder<-tempfile();dir.create(folder)
rows<-lapply(1:4,function(i)cbind(as.double(seq_len(450)+(i-1)*450),matrix(rnorm(450*3),450,3),matrix(runif(450*13),450,13)))
paths<-file.path(folder,paste0('spool_',1:4,'_0.bin'));for(i in 1:4)write_records(paths[i],rows[[i]])
for(budget in c(0,100,2*length(rows[[1]])*8,1e7)) {
 cache<-.Call('pn_spatial_cache_create',17L,budget,PACKAGE='cloudweaverR')
 for(pass in 1:2)for(i in 1:4) {
  order<-paths[c(i,setdiff(1:4,i))]
  reference<-.Call('pn_spatial_context',order,c(0,0),2,128L,17L,99,PACKAGE='cloudweaverR')
  actual<-.Call('pn_spatial_context_cached',cache,order,c(0,0),2,128L,99,PACKAGE='cloudweaverR')
  stopifnot(identical(reference,actual))
  for(start in c(0,420,450,460)) {
   actual<-.Call('pn_spatial_cache_rows',cache,paths[i],start,40L,PACKAGE='cloudweaverR')
   expected<-if(start<450)rows[[i]][seq.int(start+1,min(450,start+40)),,drop=FALSE]else matrix(numeric(),0,17)
   stopifnot(identical(actual,expected))
  }
 }
 stats<-.Call('pn_spatial_cache_stats',cache,PACKAGE='cloudweaverR');stopifnot(stats$peak_bytes<=budget)
}
bad<-file.path(folder,'bad.bin');writeBin(as.double(1:3),bad)
stopifnot(inherits(try(.Call('pn_spatial_cache_rows',cache,bad,0,40L,PACKAGE='cloudweaverR'),silent=TRUE),'try-error'))
schema<-list(center=seq_len(13)/10,scale=seq_len(13)/3,coordinate_channels=1:3)
q<-list(list(rows=rows[[1]][1:300,]),list(rows=rows[[2]][1:30,]))
packed<-get('.spatial_pack',ns)(q,schema);x<-array(0,c(2,300,3));f<-array(0,c(2,13,300))
for(i in 1:2){r<-q[[i]]$rows;xyz<-sweep(r[,2:4],2,colMeans(r[,2:4]));features<-r[,-(1:4)];features[,1:3]<-xyz;features<-sweep(sweep(features,2,schema$center),2,schema$scale,'/');ix<-c(seq_len(nrow(r)),rep(1L,300-nrow(r)));x[i,,]<-xyz[ix,];f[i,,]<-t(features[ix,])}
stopifnot(identical(x,packed$xyz),identical(f,packed$features))
p<-array(runif(2*300*3),c(2,300,3));mass<-apply(p,c(1,2),sum);for(k in 1:3)p[,,k]<-p[,,k]/mass
masks<-list(rep(c(TRUE,FALSE),150),rep(c(FALSE,TRUE),15))
dest<-file.path(folder,c('one.bin','two.bin'));refs<-paste0(dest,'.ref')
.Call('pn_spatial_write',dest,lapply(q,`[[`,'rows'),masks,p,PACKAGE='cloudweaverR')
for(i in 1:2){n<-nrow(q[[i]]$rows);prob<-matrix(p[i,seq_len(n),,drop=FALSE],n,3);write_records(refs[i],cbind(q[[i]]$rows[masks[[i]],1],prob[masks[[i]],],1));stopifnot(identical(readBin(dest[i],'raw',n=1e7),readBin(refs[i],'raw',n=1e7)))}
combined<-file.path(folder,'positioned.bin');stopifnot(file.create(combined))
.Call('pn_spatial_write_at',rep(combined,2),rev(lapply(q,`[[`,'rows')),rev(masks),p[2:1,,,drop=FALSE],c(sum(masks[[1]]),0),PACKAGE='cloudweaverR')
stopifnot(identical(readBin(combined,'raw',n=1e7),c(readBin(refs[1],'raw',n=1e7),readBin(refs[2],'raw',n=1e7))))
context<-rows[[1]];core<-rows[[2]][1:50,];grid<-cloudweaverR:::cloudweaver_voxel_sample(context[,2:4],.2);prob<-1/grid$counts[grid$map]
set.seed(99);a<-get('.core_context_rows',ns)(core,context,256,.2);seed<-.Random.seed
set.seed(99);b<-get('.core_context_rows',ns)(core,context,256,context_probability=prob)
stopifnot(identical(a,b),identical(seed,.Random.seed))
cat('PASS: cache eviction/bypass, exact reservoirs/core slices, exact packing, exact output bytes, sampling and RNG\n')

if(nzchar(Sys.getenv('POINTNEXT_NATIVE_DLL'))&&torch::cuda_is_available()) {
 library(torch);cloudweaverR:::pointnext_native_load();torch_manual_seed(15)
 xyz<-matrix(runif(1800*3,-3,3),1800,3)
 contract<-list(version=1L,mode='core_context',core_size=2,crop_radius=2,core_budget=128L,context_pool_size=512L,seed=2026L,context_cell_size=.2)
 model<-cloudweaverR:::pointnext_s(3,1:3,device='cuda',width=8L,neighbors=8L);model$config$crop_contract<-contract
 reader<-function(){offset<-0L;function(n){if(offset>=nrow(xyz))return(NULL);ix<-seq.int(offset+1L,min(nrow(xyz),offset+n));offset<<-max(ix);list(id=as.double(ix),xyz=xyz[ix,,drop=FALSE],features=xyz[ix,,drop=FALSE])}}
 run<-function(dir,engine='batched')cloudweaverR:::predict_pointnext_stream(model,reader(),dir,'execution-fixture',point_budget=256,read_points=100,batch_size=4,spatial_votes=3,probabilities=TRUE,spatial_engine=engine)
 reference<-read.csv(run(file.path(folder,'reference'),'reference')$output)
 before<-.Random.seed;fresh_dir<-file.path(folder,'batched');report<-run(fresh_dir);stopifnot(identical(before,.Random.seed));actual<-read.csv(report$output)
 stopifnot(all(actual$coverage==3),identical(reference$label,actual$label),max(abs(as.matrix(reference[,6:8])-as.matrix(actual[,6:8])))<1e-5,report$timing$execution$max_batch==4)
 stopifnot(identical(actual,read.csv(run(fresh_dir)$output)))
 # Simulate interruption with a batch in flight; only complete tiles may survive.
 original<-get('.spatial_submit',ns);calls<-0L
 faulty<-function(model,packed){calls<<-calls+1L;if(calls==4L)stop('injected interruption');original(model,packed)}
 assignInNamespace('.spatial_submit',faulty,'cloudweaverR');resume_dir<-file.path(folder,'resume')
 failed<-try(run(resume_dir),silent=TRUE);assignInNamespace('.spatial_submit',original,'cloudweaverR')
 stopifnot(inherits(failed,'try-error'),length(list.files(resume_dir,pattern='[.]tmp$'))>0)
 resumed<-read.csv(run(resume_dir)$output)
 stopifnot(all(resumed$coverage==3),identical(actual$label,resumed$label),max(abs(actual$confidence-resumed$confidence))<1e-5,!length(list.files(resume_dir,pattern='[.]tmp$')))
 cat('PASS: GPU reference agreement, cross-tile batches, three-vote coverage, RNG preservation, interrupted restart\n')
}
