.cloudweaver_canonical_config <- function(config) {
  if(identical(config$family,'dales_als'))config$family<-'wui_als'
  if(identical(config$feature_schema$preprocessing$family,'dales_als'))
    config$feature_schema$preprocessing$family<-'wui_als'
  if(identical(config$model_spec$family,'dales_als'))config$model_spec$family<-'wui_als'
  config
}

.cloudweaver_confidence_alias <- function(las) {
  if(!'pred_conf'%in%names(las@data)&&'pred_confidence'%in%names(las@data)) {
    las@data<-data.table::as.data.table(as.list(las@data))
    confidence<-las$pred_confidence
    las<-lidR::remove_lasattribute(las,'pred_confidence')
    las<-lidR::add_lasattribute_manual(las,confidence,'pred_conf','Winning-class probability','float')
  }
  las
}

.cloudweaver_export_fields <- function(las) {
  las<-.cloudweaver_confidence_alias(las)
  allowed<-c('pred_label','pred_conf','hag','foliage_prob','treeID')
  # Header-declared extra bytes are separate from standard LAS attributes.
  # Standard coordinates/intensity/RGB/classification/etc. are retained.
  extras<-names(las@header@VLR$Extra_Bytes$`Extra Bytes Description`)
  for(field in setdiff(extras,allowed))las<-lidR::remove_lasattribute(las,field)
  las
}

.cloudweaver_save_point_diagnostics <- function(las,path) {
  fields<-intersect(c('tree_included','arbor_status','foliage_link_m'),names(las@data))
  saveRDS(list(format='cloudweaver-point-diagnostics-v1',points=nrow(las@data),
    row_order='Same one-based point order as the attributed output LAS/LAZ',
    fields=as.list(las@data[,fields,with=FALSE])),path)
  invisible(path)
}

# Backward-compatible API name; new code should use cloudweaver_wui_schema.
cloudweaver_dales_schema <- function(...) {
  .Deprecated("cloudweaver_wui_schema")
  cloudweaver_wui_schema(...)
}
