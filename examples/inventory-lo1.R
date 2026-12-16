# Optional fourth demonstration: semantic labels -> tree IDs and measurements.
source(file.path('examples','lo1-common.R'))
run_lo1_inventory <- function(model=lo1_forest_model(root),device='cuda',ivf=FALSE,
    output_dir=file.path('results','LO-1','inventory'),root='.') {
  lo1_require()
  if(is.character(model))model<-cloudweaveR::cloudweaver_load_model(model,device)
  if(!identical(model$config$family,'forest_tls_mls'))stop('Use the forest TLS/MLS model for LO-1')
  inputs<-lo1_inputs(root);lo1_new_output(output_dir)
  result<-cloudweaveR::cloudweaver_inventory_file(inputs[['C']],model,output_dir,
    device=device,ivf=ivf,write_semantic=TRUE)
  print(result$paths)
  invisible(result$paths)
}
if(sys.nframe()==0L)run_lo1_inventory()
