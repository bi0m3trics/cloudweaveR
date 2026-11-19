# Stream a sidecar onto the original DALES LAS without materializing the cloud.
pointnext_write_segmented_las <- function(path,predictions,output,classes=1:8,read_points=32768L) {
 if(!file.exists(path)||!file.exists(predictions))stop('source LAS and predictions CSV are required')
 if(file.exists(output))stop('segmented output already exists; choose a new path')
 if(!grepl('[.]las$',path,ignore.case=TRUE)||!grepl('[.]la[sz]$',output,ignore.case=TRUE))stop('source must be LAS; output must be LAS or LAZ')
 if(any(!is.finite(classes))||any(classes!=as.integer(classes))||any(classes<0|classes>255))stop('pred_label supports integer class codes 0..255')
 if(length(read_points)!=1||!is.finite(read_points)||read_points<1||read_points>1e6||read_points!=as.integer(read_points))stop('invalid read_points')
 compress<-grepl('[.]laz$',output,ignore.case=TRUE)
 if(compress&&!requireNamespace('rlas',quietly=TRUE))stop('rlas required for LAZ output')
 dir.create(dirname(output),recursive=TRUE,showWarnings=FALSE)
 source<-normalizePath(path,winslash='/');info<-.Call('pn_las_info',source,PACKAGE='cloudweaverR')
 bytes<-tempfile('pointnext-labels-',tmpdir=dirname(output),fileext='.bin')
 las<-tempfile('pointnext-segmented-',tmpdir=dirname(output),fileext='.las')
 laz<-tempfile('pointnext-segmented-',tmpdir=dirname(output),fileext='.laz')
 audit<-tempfile('pointnext-audit-',tmpdir=dirname(output),fileext='.las')
 on.exit(unlink(c(bytes,las,laz,audit)),add=TRUE)
 input<-file(predictions,'rt');labels<-file(bytes,'wb');on.exit({try(close(input),silent=TRUE);try(close(labels),silent=TRUE)},add=TRUE)
 header<-readLines(input,1);columns<-utils::read.csv(text=header,check.names=FALSE)
 required<-c('source_id','point_id','label','confidence','coverage')
 if(!all(required%in%names(columns)))stop('prediction CSV columns unavailable')
 count<-0;source_id<-NULL
 repeat {
  lines<-readLines(input,read_points);if(!length(lines))break
  d<-utils::read.csv(text=paste(c(header,lines),collapse='\n'),colClasses='character',check.names=FALSE)
  ids<-as.numeric(d$point_id);value<-as.numeric(d$label);coverage<-as.numeric(d$coverage);confidence<-as.numeric(d$confidence)
  if(anyNA(ids)||any(ids!=count+seq_len(nrow(d)))||anyNA(value)||any(!value%in%classes)||any(!is.finite(coverage))||any(coverage<1)||any(!is.finite(confidence))||any(confidence<0|confidence>1))stop('prediction IDs, class codes, confidence or coverage are invalid')
  if(is.null(source_id))source_id<-d$source_id[1]
  if(anyNA(d$source_id)||any(d$source_id!=source_id))stop('mixed prediction sources')
  writeBin(as.raw(value),labels);count<-count+nrow(d)
 }
 close(input);close(labels)
 if(count!=info$count)stop('prediction point count differs from source')
 invisible(.Call('pn_las_append_label',source,las,bytes,PACKAGE='cloudweaverR'))
 candidate<-las;verify<-las
 if(compress) {
  rlas::read_and_write.las(las,laz,filter='-keep_every_nth 1')
  rlas::read_and_write.las(laz,audit,filter='-keep_every_nth 1');candidate<-laz;verify<-audit
 }
 actual_info<-.Call('pn_las_info',verify,PACKAGE='cloudweaverR');if(actual_info$count!=count)stop('segmented round-trip count changed')
 label_input<-file(bytes,'rb');on.exit(try(close(label_input),silent=TRUE),add=TRUE)
 confusion<-matrix(0,length(classes),length(classes));has_truth<-FALSE
 for(start in seq(0,count-1,by=read_points)) {
  n<-as.integer(min(read_points,count-start))
  original<-.Call('pn_las_read',source,as.double(start),n,PACKAGE='cloudweaverR')
  actual<-.Call('pn_las_read',verify,as.double(start),n,PACKAGE='cloudweaverR')
  expected<-as.integer(readBin(label_input,'raw',n))
  if(!identical(original$xyz,actual$xyz)||!identical(original$attributes,actual$attributes[,names(original$attributes),drop=FALSE])||!identical(as.integer(actual$attributes$pred_label),expected))stop('segmented round-trip altered coordinates, source attributes or predictions')
  if('SemClass'%in%names(original$attributes)) {
   has_truth<-TRUE;truth<-match(original$attributes$SemClass,classes);pred<-match(expected,classes);valid<-!is.na(truth)
   confusion<-confusion+matrix(tabulate((truth[valid]-1L)*length(classes)+pred[valid],nbins=length(classes)^2),length(classes),byrow=TRUE)
  }
 }
 close(label_input)
 provenance<-list(source=source,source_sha256=digest::digest(file=source,algo='sha256'),prediction_source_id=source_id,predictions_sha256=digest::digest(file=predictions,algo='sha256'),points=count,classes=classes,attribute='pred_label',type='uchar',all_points_audited=TRUE)
 if(has_truth)provenance$metrics<-.metrics_cm(confusion,classes)
 if(!file.rename(candidate,output))stop('segmented output commit failed')
 provenance$output<-normalizePath(output,winslash='/');provenance$output_sha256<-digest::digest(file=output,algo='sha256')
 .atomic_rds(provenance,paste0(output,'.rds'));invisible(provenance)
}
