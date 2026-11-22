if(nzchar(Sys.getenv('POINTNEXT_NATIVE_DLL'))&&torch::cuda_is_available()) {
 library(cloudweaverR);library(torch);cloudweaverR:::pointnext_native_load();set.seed(8);torch_manual_seed(8)
 xyz<-matrix(runif(256*3),ncol=3);features<-cbind(xyz,xyz[,3],rep(.5,256),0,0,1)
 a<-list(xyz=xyz,features=features,labels=rep(1:8,32),supervise=rep(c(TRUE,FALSE),each=128))
 b<-a;b$labels<-rev(b$labels)
 schema<-cloudweaverR:::pointnext_dales_schema();training<-pointnext_dataset(list(a,a),c('A','A'),256,schema);training$banks<-list(list(a,a),list(b,b));training$signature<-'bank-fixture'
 validation<-pointnext_dataset(list(a),'B',256,schema)
 m<-cloudweaverR:::pointnext_dales_s(device='cuda',feature_schema=schema,radius_schedule='hierarchical')
 folder<-tempfile();dir.create(folder)
 aug<-list(mode='rigid_scale',yaw=TRUE,scale=c(.9,1.1))
 first<-cloudweaverR:::train_pointnext(m,training,validation,epochs=2,max_epochs_this_run=1,batch_size=2,augment=aug,label_smoothing=.05,loss='ce_lovasz',checkpoint_dir=folder)
 stopifnot(first$history[[1]]$bank==1L,is.finite(first$history[[1]]$loss))
 loaded<-cloudweaverR:::load_pointnext(file.path(folder,'latest.pt'),'cuda')
 second<-cloudweaverR:::train_pointnext(loaded,training,validation,epochs=2,batch_size=2,augment=aug,label_smoothing=.05,loss='ce_lovasz',checkpoint_dir=folder,resume=file.path(folder,'latest.pt'))
 stopifnot(second$history[[1]]$bank==2L,second$epoch==2L)
 changed<-training;changed$banks<-NULL
 stopifnot(inherits(try(cloudweaverR:::train_pointnext(loaded,changed,validation,epochs=2,batch_size=2,augment=aug,label_smoothing=.05,loss='ce_lovasz',checkpoint_dir=folder,resume=file.path(folder,'latest.pt')),silent=TRUE),'try-error'))
 x<-getFromNamespace('.block','cloudweaverR')(validation,1,m);stopifnot(sum(as.array(x$y$cpu())>0)==128)
 cat('Core supervision, augmented Lovasz training, bank resume and sampling mismatch rejection passed\n')
}
