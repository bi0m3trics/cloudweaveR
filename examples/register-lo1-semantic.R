# From the repo root: Rscript examples/register-lo1-semantic.R
# Classify each scan once, then register using shared forest semantics/HAG.
source(file.path('examples','lo1-common.R'))
run_lo1_semantic <- function(model=lo1_forest_model(root),device='cuda',ivf=FALSE,
    output_dir=file.path('results','LO-1','semantic-registration'),root='.',bounds=NULL) {
  lo1_require()
  if(is.character(model))model<-cloudweaveR::cloudweaver_load_model(model,device)
  if(!identical(model$config$family,'forest_tls_mls'))stop('Use the forest TLS/MLS model for LO-1')
  inputs<-lo1_inputs(root);lo1_new_output(output_dir)
  inputs<-lo1_crop_inputs(inputs,bounds,file.path(output_dir,'input-crops'))
  prepared<-inputs
  for(id in names(inputs)) {
    prepared[[id]]<-file.path(output_dir,paste0('station-',id,'-semantic.laz'))
    result<-cloudweaveR::segment_lidar(inputs[[id]],model,output=prepared[[id]],ivf=ivf,
      work_dir=file.path(output_dir,paste0('work-',id)),batch_size=16L)
    rm(result);gc()
  }
  result<-lo1_register_pairs(prepared,output_dir,semantic=TRUE)
  saveRDS(list(ivf=ivf,device=device,bounds=bounds,classified_inputs=inputs),file.path(output_dir,'semantic-settings.rds'))
  print(result$pairs);print(result$merged)
  invisible(result)
}
if(sys.nframe()==0L)run_lo1_semantic()
