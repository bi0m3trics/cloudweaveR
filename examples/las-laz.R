# Real training inputs: separate sites, pre-cropped RDS blocks (>=256 points).
library(cloudweaverR);pointnext_native_load()
schema<-list(names=c('Intensity','Red','Green','Blue'),center=rep(0,4),scale=rep(65535,4),units=rep('LAS uint16',4),missing='error')
model<-pointnext_s(4,classes=c(2L,3L,4L,5L,6L),device='cuda',feature_schema=schema)
# Prepare bounded blocks from each acquisition. For dense/unsorted sites,
# spatially partition acquisitions before this step so each file is a local tile.
prepare_site<-function(input,folder) {
 dir.create(folder,recursive=TRUE,showWarnings=FALSE)
 if(grepl("[.]laz$",input,ignore.case=TRUE)) {
  uncompressed<-file.path(folder,'source.las')
  rlas::read_and_write.las(input,uncompressed,filter='-keep_every_nth 1');input<-uncompressed
 }
 reader<-pointnext_las_reader(input,schema$names);i<-0L
 repeat {b<-reader(4096L);if(is.null(b))break;if(nrow(b$xyz)<256)next;i<-i+1L
  saveRDS(list(xyz=b$xyz,features=b$features,labels=b$attributes$Classification),file.path(folder,sprintf('block-%06d.rds',i)))
 }
}
prepare_site('site-A.laz','blocks/site-A')
prepare_site('site-B.laz','blocks/site-B')
# Each RDS contains coordinates, features in schema order, and original class labels.
training_files<-list.files('blocks/site-A',pattern='[.]rds$',full.names=TRUE)
validation_files<-list.files('blocks/site-B',pattern='[.]rds$',full.names=TRUE)
stopifnot(length(training_files)>0,length(validation_files)>0)
train<-pointnext_dataset(training_files,rep('site-A',length(training_files)),4096,feature_schema=schema)
val<-pointnext_dataset(validation_files,rep('site-B',length(validation_files)),4096,feature_schema=schema)
fit<-train_pointnext(model,train,val,epochs=100,checkpoint_dir='lidar-checkpoints',class_weights=rep(1,5))
model<-load_pointnext('lidar-checkpoints/best.pt','cuda')
result<-predict_pointnext_las(model,'acquisition.laz','prediction-run',tile_size=20,halo=2,point_budget=4096,overlap=.25,read_points=32768,batch_size=2,memory_budget_mb=256,probabilities=TRUE)
print(result)
# predictions.csv joins original records by source SHA256 + 1-based point_id.
# Semantic classes do not identify separate individual trees.

