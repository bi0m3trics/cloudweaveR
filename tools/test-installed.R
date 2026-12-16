# Rscript --vanilla tools/test-installed.R INSTALL_ROOT
# Use a fresh process without development runtime/library/model overrides.
args<-commandArgs(TRUE)
if(length(args)!=1L)stop('Supply the installation base printed by Setup.')
stopifnot(!'torch'%in%loadedNamespaces(),!'cloudweaveR'%in%loadedNamespaces())
source(file.path(args[1],'activate.R'))
stopifnot(as.character(packageVersion('cloudweaveR'))=='0.3.9',
 torch::torch_is_installed(),torch::cuda_is_available())
root<-Sys.getenv('CLOUDWEAVER_HOME')
receipt<-readRDS(file.path(root,'installation.rds'))
stopifnot(identical(receipt$version,'0.3.9'),
 receipt$gpu$point_operations,receipt$gpu$convolution_backward,
 receipt$gpu$proof$gradient,receipt$gpu$proof$nondefault_stream)
for(family in c('forest_tls_mls','wui_als')) {
  checkpoint<-file.path(root,'models',family,'best.pt')
  stopifnot(identical(unname(tools::sha256sum(checkpoint)),receipt$models[[family]]$sha256))
  model<-cloudweaveR::cloudweaver_load_model(checkpoint,device='cuda');model$eval()
  xyz<-torch::torch_randn(c(1,256,3),device='cuda')
  features<-torch::torch_randn(c(1,model$config$in_channels,256),device='cuda')
  output<-torch::with_no_grad(model(xyz,features))
  stopifnot(as.logical(output$isfinite()$all()$item()))
  saved<-tempfile(fileext='.pt');cloudweaveR:::save_pointnext(model,saved)
  restored<-cloudweaveR::cloudweaver_load_model(saved,device='cuda');restored$eval()
  repeat_output<-torch::with_no_grad(restored(xyz,features))
  stopifnot(torch::torch_allclose(output,repeat_output,rtol=1e-5,atol=1e-6))
  unlink(saved)
  message('PASS: installed ',family,' CUDA forward and save/load equivalence.')
}
cat('PASS: fresh-process generated activation, runtime, native backend, both checkpoint hashes, GPU receipt and per-model CUDA save/load.\n')
