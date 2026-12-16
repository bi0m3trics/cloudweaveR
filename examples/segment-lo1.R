# From the repo root: Rscript examples/segment-lo1.R
# Activate cloudweaveR 0.3.9 first, or source and pass your checkpoint to the function.
source(file.path('examples','lo1-common.R'))
run_lo1_segmentation <- function(model=lo1_forest_model(root),device='cuda',ivf=FALSE,
    output_dir=file.path('results','LO-1','segmentation'),root='.',bounds=NULL) {
  lo1_require()
  if(is.character(model))model<-cloudweaveR::cloudweaver_load_model(model,device)
  if(!identical(model$config$family,'forest_tls_mls'))stop('Use the forest TLS/MLS model for LO-1')
  inputs<-lo1_inputs(root);lo1_new_output(output_dir)
  inputs<-lo1_crop_inputs(inputs['C'],bounds,file.path(output_dir,'input-crops'))
  output<-file.path(output_dir,'LO-1-C_segmented.laz')
  result<-cloudweaveR::segment_lidar(inputs[['C']],model,output=output,
    work_dir=file.path(output_dir,'work'),ivf=ivf,ground_method='ptd',batch_size=16L)
  print(table(result$pred_label))
  invisible(list(output=output,points=nrow(result@data),ivf=ivf))
}
if(sys.nframe()==0L)run_lo1_segmentation()
