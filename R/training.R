.pointnext_loss <- function(logits,target,weights=NULL,label_smoothing=.2) {
 hard<-torch::nnf_cross_entropy(logits,target,weight=weights,ignore_index=-100L,reduction='none')
 logp<-torch::nnf_log_softmax(logits,dim=2)
 smooth<-if(is.null(weights))-logp$mean(dim=2)else -(logp*weights$view(c(1,-1,1)))$mean(dim=2)
 valid<-target$gt(0)$to(dtype=logits$dtype)
 denom<-if(is.null(weights))valid$sum()else (weights$index_select(1,target$clamp_min(1L)$to(dtype=torch::torch_long())$reshape(c(-1)))$view(target$size())*valid)$sum()
 ((1-label_smoothing)*hard+label_smoothing*smooth*valid)$sum()/denom$clamp_min(1e-12)
}
pointnext_dataset <- function(blocks,sites,point_budget=4096L,feature_schema=NULL) {
 if(!is.list(blocks) && !is.character(blocks))stop('blocks must be a list or paths to RDS blocks')
 if(length(blocks)!=length(sites)||anyNA(sites)||point_budget<256)stop('one site per block and point_budget>=256 required')
 structure(list(blocks=blocks,sites=as.character(sites),point_budget=as.integer(point_budget),feature_schema=feature_schema),class='pointnext_dataset')
}
.block <- function(dataset,i,model,training=FALSE,augment=FALSE) {
 b<-if(inherits(dataset,'pointnext_dynamic_forest_dataset')) .cloudweaver_dynamic_forest_block(dataset,i) else dataset$blocks[[i]];if(is.character(b))b<-readRDS(b)
 if(training&&!is.null(model$config$density_augmentation)) {
  spec<-model$config$density_augmentation
  if(!identical(spec$kind,'random_retention')||length(spec$keep)!=2L||any(!is.finite(spec$keep))||spec$keep[1]<=0||spec$keep[2]>1||spec$keep[1]>spec$keep[2])stop('Invalid training density augmentation')
  n<-nrow(b$xyz);keep<-which(runif(n)<runif(1,spec$keep[1],spec$keep[2]))
  if(length(keep)<256L)keep<-sort(unique(c(keep,sample.int(n,min(n,256L)))))
  padding<-if(length(keep)<n)sample(keep,n-length(keep),replace=TRUE)else integer();index<-c(keep,padding)
  mask<-if(is.null(b$supervise))rep(TRUE,n)else b$supervise
  b$xyz<-b$xyz[index,,drop=FALSE];b$features<-b$features[index,,drop=FALSE];b$labels<-b$labels[index]
  b$supervise<-c(mask[keep],rep(FALSE,length(padding)))
 }
 xyz<-as.matrix(b$xyz);features<-as.matrix(b$features)
 if(ncol(xyz)!=3 || nrow(xyz)!=nrow(features)||ncol(features)!=model$config$in_channels||any(!is.finite(xyz))||any(!is.finite(features)))stop('invalid block coordinates/features')
 if(length(b$labels)!=nrow(xyz))stop('one label per point required')
 if(nrow(xyz)<256)stop('training/evaluation blocks require at least 256 points')
 sel<-seq_len(nrow(xyz));if(training && length(sel)>dataset$point_budget)sel<-sample(sel,dataset$point_budget)
 xyz<-xyz[sel,,drop=FALSE];features<-features[sel,,drop=FALSE]
 origin<-colMeans(xyz);xyz<-sweep(xyz,2,origin)
 if(training && isTRUE(augment)){xyz<-xyz*runif(1,.9,1.1);xyz<-xyz+pmax(-.02,pmin(.02,matrix(rnorm(length(xyz),sd=.005),ncol=3)))}
 if(training && is.list(augment)) {
  transformed<-.augment_geometric(xyz,features,model$config$feature_schema,if(augment$yaw)runif(1,-pi,pi)else 0,runif(1,augment$scale[1],augment$scale[2]))
  xyz<-transformed$xyz;features<-transformed$features
  if(isTRUE(augment$reflect)&&runif(1)<.5)xyz[,1]<- -xyz[,1]
 }
 schema<-model$config$feature_schema;if(length(schema$coordinate_channels))features[,schema$coordinate_channels]<-xyz
 features<-sweep(sweep(features,2,schema$center),2,schema$scale,'/')
 labels<-match(b$labels[sel],model$config$classes);labels[is.na(labels)]<--100L
 if(!is.null(b$supervise)) {
  if(length(b$supervise)!=nrow(b$xyz)||anyNA(b$supervise))stop('invalid supervision mask')
  labels[!b$supervise[sel]]<--100L
 }
 dev<-model$parameters[[1]]$device
 list(x=torch::torch_tensor(array(xyz,c(1,nrow(xyz),3)),dtype=torch::torch_float(),device=dev),f=torch::torch_tensor(array(t(features),c(1,ncol(features),nrow(features))),dtype=torch::torch_float(),device=dev),y=torch::torch_tensor(array(labels,c(1,length(labels))),dtype=torch::torch_long(),device=dev),labels=labels)
}
.metrics_cm <- function(cm,classes) {
 div<-function(a,b)ifelse(b>0,a/b,NA_real_);tp<-diag(cm);precision<-div(tp,colSums(cm));recall<-div(tp,rowSums(cm));iou<-div(tp,rowSums(cm)+colSums(cm)-tp);f1<-div(2*tp,rowSums(cm)+colSums(cm))
 dimnames(cm)<-list(truth=as.character(classes),prediction=as.character(classes))
 per<-data.frame(class=classes,precision=precision,recall=recall,F1=f1,IoU=iou,support=rowSums(cm))
 list(per_class=per,macro=colMeans(per[,2:5,drop=FALSE],na.rm=TRUE),accuracy=div(sum(tp),sum(cm)),confusion=cm)
}
pointnext_metrics <- function(truth,prediction,classes,ignore=NULL) {
 t<-match(truth,classes);p<-match(prediction,classes);valid<-!is.na(t)&!is.na(p)&!(truth%in%ignore)
 k<-length(classes);cm<-matrix(tabulate((t[valid]-1L)*k+p[valid],nbins=k*k),nrow=k,byrow=TRUE,dimnames=list(truth=as.character(classes),prediction=as.character(classes)))
 .metrics_cm(cm,classes)
}

evaluate_pointnext <- function(model,dataset,ignore=NULL,batch_size=1L) {
 if(length(batch_size)!=1L||!is.numeric(batch_size)||!is.finite(batch_size)||batch_size<1L||batch_size!=as.integer(batch_size))stop('batch_size must be one positive integer')
 batch_size<-as.integer(batch_size)
 model$eval();k<-length(model$config$classes);cm<-matrix(0,k,k)
 pending<-list();pending_n<-integer();pending_points<-NA_integer_
 flush<-function() {
  if(!length(pending))return(invisible(NULL))
  x<-torch::torch_cat(lapply(pending,function(value)value$x),dim=1)
  f<-torch::torch_cat(lapply(pending,function(value)value$f),dim=1)
  predictions<-torch::with_no_grad(model(x,f)$argmax(dim=2))
  for(j in seq_along(pending)) {
   pred<-as.integer(predictions[j,]$cpu())[seq_len(pending_n[[j]])]
   truth<-pending[[j]]$labels[seq_len(pending_n[[j]])]
   valid<-truth>0 & !(model$config$classes[pmax(1L,truth)]%in%ignore)
   cm<<-cm+matrix(tabulate((truth[valid]-1L)*k+pred[valid],nbins=k*k),k,k,byrow=TRUE)
  }
  pending<<-list();pending_n<<-integer();pending_points<<-NA_integer_
  invisible(NULL)
 }
 if(inherits(dataset,'pointnext_dynamic_forest_dataset')) {
  for(i in seq_along(dataset$blocks)) {
   v<-.block(dataset,i,model);n<-v$x$size(2);points<-n
   if(length(pending)&&(length(pending)>=batch_size||points!=pending_points))flush()
   pending[[length(pending)+1L]]<-v;pending_n<-c(pending_n,n);pending_points<-points
  }
  flush();return(.metrics_cm(cm,model$config$classes))
 }
 for(i in seq_along(dataset$blocks)) {
  # Evaluation uses bounded sequential chunks, without random subsampling.
  b<-dataset$blocks[[i]];if(is.character(b))b<-readRDS(b)
  for(start in seq(1,nrow(b$xyz),by=dataset$point_budget)) {
   ix<-start:min(nrow(b$xyz),start+dataset$point_budget-1L); if(length(ix)<256)ix<-c(ix,rep(ix[1],256-length(ix)))
   tiny<-pointnext_dataset(list(list(xyz=b$xyz[ix,,drop=FALSE],features=b$features[ix,,drop=FALSE],labels=b$labels[ix],supervise=if(is.null(b$supervise))NULL else b$supervise[ix])),dataset$sites[i],dataset$point_budget)
   v<-.block(tiny,1,model);n<-min(dataset$point_budget,nrow(b$xyz)-start+1L)
   points<-v$x$size(2)
   if(length(pending)&&(length(pending)>=batch_size||points!=pending_points))flush()
   pending[[length(pending)+1L]]<-v;pending_n<-c(pending_n,n);pending_points<-points
  }
 }
 flush()
 .metrics_cm(cm,model$config$classes)
}

.atomic_torch_save <- function(object,path) {
 dir.create(dirname(path),recursive=TRUE,showWarnings=FALSE);tmp<-paste0(path,'.tmp');torch::torch_save(object,tmp)
 if(file.exists(path)) {bak<-paste0(path,'.bak');if(file.exists(bak))unlink(bak);if(!file.rename(path,bak))stop('checkpoint is locked')}
 if(!file.rename(tmp,path))stop('checkpoint rename failed; recover .bak file')
}
save_pointnext <- function(model,path,optimizer=NULL,epoch=0L,scheduler=NULL,training=NULL,best=-Inf) {
 rng<-list(R=if(exists('.Random.seed',.GlobalEnv))get('.Random.seed',.GlobalEnv)else NULL,cpu=torch::torch_get_rng_state(),cuda=if(torch::cuda_is_available())torch::cuda_get_rng_state()else NULL)
 .atomic_torch_save(list(format='pointnextR-v1',config=model$config,model=model$state_dict(),optimizer=if(is.null(optimizer))NULL else optimizer$state_dict(),epoch=epoch,scheduler=scheduler,training=training,best=best,rng=rng),path);invisible(path)
}
load_pointnext <- function(path,device='cpu',resume=FALSE) {
 .cloudweaver_require_torch()
 state<-torch::torch_load(path,device=device);if(!identical(state$format,'pointnextR-v1'))stop('unsupported checkpoint format')
 state$config<-.cloudweaver_canonical_config(state$config)
 state$config$feature_schema<-.cloudweaver_restore_schema_classes(state$config$feature_schema)
 cfg<-state$config;model<-.model(cfg);model$to(device=device);model$load_state_dict(state$model);model$eval()
 if(resume)list(model=model,state=state)else model
}
train_pointnext <- function(model,training,validation,epochs=100L,lr=.01,min_lr=1e-5,weight_decay=1e-4,class_weights=NULL,ignore=NULL,label_smoothing=.2,seed=1L,augment=TRUE,checkpoint_dir='checkpoints',resume=NULL,max_epochs_this_run=epochs,batch_size=1L,validation_batch_size=batch_size,verbose=TRUE,loss=c('ce','ce_lovasz','focal'),focal_gamma=2,lovasz_weight=1,selection_metric=c('IoU','F1')) {
 loss<-match.arg(loss);selection_metric<-match.arg(selection_metric);augment<-.augmentation_spec(augment)
 if(!is.finite(label_smoothing)||label_smoothing<0||label_smoothing>=1||!is.finite(focal_gamma)||focal_gamma<0||!is.finite(lovasz_weight)||lovasz_weight<0)stop('invalid loss configuration')
 if(loss=='focal'&&label_smoothing!=0)stop('focal requires label_smoothing=0')
 if(!is.null(class_weights)&&(any(!is.finite(class_weights))||any(class_weights<0)||sum(class_weights)<=0))stop('class weights must be finite nonnegative with positive sum')
 for(ds in list(training,validation))if(!is.null(ds$feature_schema)&&!identical(ds$feature_schema,model$config$feature_schema))stop('dataset/model feature schema mismatch')
 if(!is.null(model$config$crop_contract)) {
  .core_contract(model$config$crop_contract,training$point_budget)
  if(validation$point_budget!=training$point_budget)stop('core/context training and validation point budgets differ')
  if(!is.null(model$config$crop_point_budget)&&model$config$crop_point_budget!=training$point_budget)stop('model/dataset crop point budget mismatch')
  model$config$crop_point_budget<-training$point_budget
 }
 training_sites<-if(is.null(training$source_sites))training$sites else training$source_sites
 validation_sites<-if(is.null(validation$source_sites))validation$sites else validation$source_sites
 if(length(intersect(training_sites,validation_sites)))stop('Spatial leakage: training and validation share a site/plot')
 if(epochs<1 || max_epochs_this_run<1 || batch_size<1 || validation_batch_size<1 || validation_batch_size!=as.integer(validation_batch_size))stop('epochs and batch sizes must be positive')
 validation_batch_size<-as.integer(validation_batch_size)
 set.seed(seed);torch::torch_manual_seed(seed)
 cfg<-list(epochs=as.integer(epochs),batch_size=as.integer(batch_size),validation_batch_size=validation_batch_size,lr=lr,min_lr=min_lr,weight_decay=weight_decay,class_weights=class_weights,ignore=ignore,label_smoothing=label_smoothing,augment=augment,seed=seed,training_sites=sort(unique(training_sites)),validation_sites=sort(unique(validation_sites)))
 cfg$objective<-list(loss=loss,focal_gamma=focal_gamma,lovasz_weight=lovasz_weight);cfg$selection_metric<-selection_metric
 if(!is.null(training$signature)||!is.null(validation$signature)||length(training$banks))cfg$datasets<-list(training=digest::digest(list(training$signature,training$blocks,training$banks,training$point_budget),algo='sha256'),validation=digest::digest(list(validation$signature,validation$blocks,validation$point_budget),algo='sha256'))
 if(!is.null(cfg$datasets))cfg$datasets$order_policy<-'epoch-seed-v1'
 opt<-torch::optim_adamw(model$parameters,lr=lr,weight_decay=weight_decay);first<-1L;best<--Inf
 if(!is.null(resume)) {
  st<-torch::torch_load(resume,device=model$parameters[[1]]$device)
  st$config<-.cloudweaver_canonical_config(st$config)
  st$config$feature_schema<-.cloudweaver_restore_schema_classes(st$config$feature_schema)
  if(is.null(st$training$objective))st$training$objective<-list(loss='ce',focal_gamma=2,lovasz_weight=1)
  if(is.null(st$training$selection_metric))st$training$selection_metric<-'IoU'
  if(is.null(st$training$validation_batch_size))st$training$validation_batch_size<-st$training$batch_size
  if(!identical(st$config,model$config)||!identical(st$training,cfg))stop('resume configuration or spatial split mismatch')
  model$load_state_dict(st$model);opt$load_state_dict(st$optimizer);first<-st$epoch+1L;best<-st$best
  if(!is.null(st$rng$R))assign('.Random.seed',st$rng$R,.GlobalEnv)
  torch::torch_set_rng_state(st$rng$cpu$cpu());if(!is.null(st$rng$cuda)&&torch::cuda_is_available())torch::cuda_set_rng_state(lapply(st$rng$cuda,function(x)x$cpu()))
 }
 if(first>epochs)return(invisible(list(model=model,epoch=first-1L,best=best)))
 dev<-model$parameters[[1]]$device
 weights<-if(is.null(class_weights))NULL else torch::torch_tensor(class_weights,dtype=torch::torch_float(),device=dev)
 if(!is.null(weights)&&length(class_weights)!=length(model$config$classes))stop('class_weights length mismatch')
 history<-list()
 for(epoch in seq.int(first,min(epochs,first+max_epochs_this_run-1L))) {
  epoch_started<-proc.time()[['elapsed']]
  epoch_training<-training;bank<-1L
  if(length(training$banks)){bank<-as.integer((epoch-1L)%%length(training$banks)+1L);epoch_training$blocks<-training$banks[[bank]]}
  if(inherits(epoch_training,'pointnext_dynamic_forest_dataset'))epoch_training$dynamic_forest$epoch<-as.integer(epoch)
  rate<-min_lr+(lr-min_lr)*(1+cos(pi*(epoch-1)/epochs))/2
  opt$param_groups[[1]]$lr<-rate;model$train();losses<-numeric()
  order<-if(is.null(cfg$datasets))sample(seq_along(epoch_training$blocks))else .seeded_order(length(epoch_training$blocks),seed,epoch)
  groups<-split(order,ceiling(seq_along(order)/batch_size))
  for(group in groups) {
   vs<-lapply(group,function(i).block(epoch_training,i,model,TRUE,augment))
   if(length(unique(vapply(vs,function(x)x$x$size(2),integer(1))))!=1)stop('Training batches require equal crop point counts; pre-crop blocks or use batch_size=1')
   v<-list(x=torch::torch_cat(lapply(vs,function(x)x$x),dim=1),f=torch::torch_cat(lapply(vs,function(x)x$f),dim=1),y=torch::torch_cat(lapply(vs,function(x)x$y),dim=1))
   if(length(ignore)) {ignored<-which(model$config$classes%in%ignore);for(j in ignored)v$y[v$y==j]<--100L}
   if(!as.logical(v$y$gt(0)$any()))next
   opt$zero_grad();logits<-model(v$x,v$f);objective<-.pointnext_objective(logits,v$y,weights,label_smoothing,loss,focal_gamma,lovasz_weight)
   if(!as.logical(objective$isfinite()))stop('nonfinite training loss')
   objective$backward();torch::nn_utils_clip_grad_norm_(model$parameters,10);opt$step();losses<-c(losses,as.numeric(objective$detach()$cpu()))
  }
  metrics<-evaluate_pointnext(model,validation,ignore,batch_size=validation_batch_size);score<-unname(metrics$macro[selection_metric]);if(!is.finite(score))stop('validation contains no eligible labels')
  host_memory<-tryCatch(.Call('pn_memory',PACKAGE='cloudweaveR'),error=function(error)c(working_set=NA_real_,peak_working_set=NA_real_,private_bytes=NA_real_))
  gpu_peak_bytes<-tryCatch(if(torch::cuda_is_available())torch::cuda_memory_stats()$allocated_bytes$all$peak else NA_real_,error=function(error)NA_real_)
  epoch_seconds<-proc.time()[['elapsed']]-epoch_started
  improved<-score>best;if(improved)best<-score
  scheduler<-list(kind='cosine',epoch=epoch,lr=rate,total_epochs=epochs)
  save_pointnext(model,file.path(checkpoint_dir,'latest.pt'),opt,epoch,scheduler,cfg,best)
  if(improved)save_pointnext(model,file.path(checkpoint_dir,'best.pt'),opt,epoch,scheduler,cfg,best)
  history[[length(history)+1L]]<-list(epoch=epoch,loss=mean(losses),metrics=metrics,lr=rate,bank=bank,updates=length(losses),seconds=epoch_seconds,host_memory=host_memory,gpu_peak_bytes=gpu_peak_bytes,order_hash=digest::digest(order,algo='sha256'))
  .atomic_rds(history,file.path(checkpoint_dir,sprintf('history-from-%03d.rds',first)))
  if(verbose)message(sprintf('epoch %d/%d: loss %.5f, validation mIoU %.4f, macro F1 %.4f, bank %d, lr %.6f, seconds %.1f',epoch,epochs,mean(losses),metrics$macro['IoU'],metrics$macro['F1'],bank,rate,epoch_seconds))
 }
 invisible(list(model=model,history=history,epoch=epoch,best=best))
}
