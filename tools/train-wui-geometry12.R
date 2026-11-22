# Usage: Rscript train-wui-geometry12.R PREPARED_RDS OUTPUT_DIR EPOCHS [prepare|train]
args <- commandArgs(TRUE)
stopifnot(length(args) %in% 3:4)
library(cloudweaverR); library(torch)
torch_set_num_threads(4L)
source_path <- normalizePath(args[1], winslash='/')
root <- args[2]; epochs <- as.integer(args[3]); phase <- if(length(args)==4)args[4]else 'train'
stopifnot(epochs>0,phase %in% c('prepare','train'))
dir.create(root,recursive=TRUE,showWarnings=FALSE)
input <- readRDS(source_path)
old <- input$datasets$train$feature_schema
schema <- cloudweaverR:::cloudweaver_wui_schema('geometry12',neighborhood=old$geometry$neighborhood,
  cell_size=old$geometry$cell_size,origin=old$geometry$origin)
schema$preprocessing <- old$preprocessing; schema$software <- old$software
keep <- match(schema$names,old$names)
stopifnot(!anyNA(keep),length(keep)==12L,is.null(schema$intensity),
  !any(grepl('intensity|density|count|spacing|cells',schema$names,ignore.case=TRUE)),
  identical(schema$geometry,old$geometry))
protocol <- list(version=1L,family='wui_als',preset='geometry12',initialization='random; no transferred weights',
  source_sha256=digest::digest(file=source_path,algo='sha256'),schema=schema,seed=2026L,
  crop_contract=input$contract,epochs=epochs,selection='validation macro IoU',
  retention=c(.5,1),note='Random thinning is augmentation, not a predictor; cached shape features are not recomputed after thinning.')
protocol_path <- file.path(root,'protocol.rds')
if(file.exists(protocol_path))stopifnot(identical(readRDS(protocol_path),protocol))else saveRDS(protocol,protocol_path)
prepared_path <- file.path(root,'datasets.rds')
if(!file.exists(prepared_path)) {
  paths <- unique(input$manifest$path)
  dest <- file.path(root,'crops',sprintf('crop-%05d.rds',seq_along(paths)))
  dir.create(file.path(root,'crops'),showWarnings=FALSE)
  for(i in seq_along(paths)) {
    b <- readRDS(paths[i]); stopifnot(ncol(b$features)==length(old$names))
    before <- b; b$features <- b$features[,keep,drop=FALSE]
    stopifnot(identical(b$xyz,before$xyz),identical(b$labels,before$labels),identical(b$supervise,before$supervise))
    saveRDS(b,dest[i],compress=FALSE)
    if(i%%250L==0L)message('Prepared ',i,' / ',length(paths),' crops')
  }
  remap <- function(x){ix<-match(x,paths);stopifnot(!anyNA(ix));dest[ix]}
  for(part in names(input$datasets)) {
    ds <- input$datasets[[part]]; ds$blocks<-remap(ds$blocks)
    if(length(ds$banks))ds$banks<-lapply(ds$banks,remap)
    ds$feature_schema<-schema;ds$signature<-digest::digest(list(protocol,part,ds$blocks,ds$banks),algo='sha256')
    input$datasets[[part]]<-ds
  }
  input$manifest$path<-remap(input$manifest$path);input$config$schema<-schema
  input$config$projection<-protocol
  stopifnot(!length(intersect(input$datasets$train$sites,input$datasets$validation$sites)))
  saveRDS(input,prepared_path)
}
prepared <- readRDS(prepared_path)
spec <- cloudweaver_model_spec('wui_als',epochs=epochs,seed=2026L,feature_preset='geometry12')
spec$feature_schema<-schema
initial <- file.path(root,'initial.pt')
if(!file.exists(initial)) {
  set.seed(2026L);torch_manual_seed(2026L)
  model<-cloudweaverR:::cloudweaver_build_model(spec,device='cuda')
  model$config$density_augmentation<-list(kind='random_retention',keep=c(.5,1))
  model$config$crop_contract<-prepared$contract
  model$config$crop_point_budget<-prepared$datasets$train$point_budget
  stopifnot(model$config$in_channels==12L,is.null(model$config$feature_schema$intensity))
  cloudweaverR:::save_pointnext(model,initial)
}
model<-cloudweaver_load_model(initial,'cuda')
b<-readRDS(prepared$datasets$validation$blocks[1])
p<-cloudweaverR:::predict_pointnext(model,b$xyz,b$features)$probabilities
stopifnot(all(is.finite(p)),nrow(p)==nrow(b$xyz),ncol(p)==8)
cat('Geometry-only schema, disjoint sites, preserved crops, saved checkpoint and CUDA forward verified.\n')
if(phase=='prepare')quit(status=0)
checkpoints<-file.path(root,'checkpoints');dir.create(checkpoints,showWarnings=FALSE)
latest<-file.path(checkpoints,'latest.pt')
cloudweaverR:::train_pointnext(model,prepared$datasets$train,prepared$datasets$validation,
  epochs=epochs,lr=spec$training$learning_rate,min_lr=spec$training$minimum_learning_rate,
  weight_decay=spec$training$weight_decay,class_weights=prepared$class_weights,
  label_smoothing=.2,seed=2026L,augment=FALSE,checkpoint_dir=checkpoints,
  resume=if(file.exists(latest))latest else NULL,batch_size=spec$training$batch_size,
  validation_batch_size=8L,verbose=TRUE,loss=spec$training$loss,selection_metric='IoU')
cat('Geometry-only WUI training completed.\n')
