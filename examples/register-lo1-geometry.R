# From the repo root: Rscript examples/register-lo1-geometry.R
# Four original scans, C fixed; this pathway needs no segmentation model/GPU.
source(file.path('examples','lo1-common.R'))
run_lo1_geometry <- function(output_dir=file.path('results','LO-1','geometry'),root='.',bounds=NULL) {
  lo1_require();inputs<-lo1_inputs(root);lo1_new_output(output_dir)
  inputs<-lo1_crop_inputs(inputs,bounds,file.path(output_dir,'input-crops'))
  result<-lo1_register_pairs(inputs,output_dir,semantic=FALSE)
  print(result$pairs);print(result$merged)
  invisible(result)
}
if(sys.nframe()==0L)run_lo1_geometry()
