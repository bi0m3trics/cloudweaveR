# Invoked in a clean R process by the Windows launcher.
args <- commandArgs(TRUE)
index <- normalizePath(args[1L], winslash = "/", mustWork = TRUE)
source(file.path(index, "runtime.R"))
cfg <- cw_release(index)
Sys.setenv(CUDA="12.8", TORCH_INSTALL="0")
source_dir <- Sys.getenv("CLOUDWEAVER_ASSET_SOURCE")
options(cloudweaver.setup.assets = file.path(index, "assets"))
Sys.unsetenv(c("CLOUDWEAVER_NATIVE_DLL","POINTNEXT_NATIVE_DLL"))
base <- cw_base()
cw_dir(base)
base <- normalizePath(base, winslash = "/")
root <- file.path(base, cfg[["Version"]])
cw_dir(root)
versions <- unique(c(list.dirs(base, recursive = FALSE, full.names = TRUE),
    list.dirs(file.path(Sys.getenv("LOCALAPPDATA"), "cloudweaverR"),
              recursive = FALSE, full.names = TRUE)))
tag <- cfg[["Tag"]]
deps <- cw_shared(index, "dependencies", base,
                  c(file.path(versions, "library"), list.dirs(file.path(base,"shared","dependencies"), recursive=FALSE)),
                  source_dir)
installed_torch <- file.path(.libPaths(), "torch")
.libPaths(c(deps, .Library))
lib <- cw_shared(index, "package", base,
                 c(file.path(versions, "library"), list.dirs(file.path(base,"shared","package"), recursive=FALSE)),
                 source_dir)
.libPaths(c(lib, deps, .libPaths()))
runtime <- cloudweaver_install_runtime(index, source_dir, base, installed_torch)
for (family in c("forest_tls_mls", "wui_als")) {
  cw_install_component(cw_index(index, family), file.path(root, "models", family),
                       file.path(versions, "models", family), source_dir, tag)
}
activation <- cw_activation(root, lib, deps, runtime)
eval(parse(text = activation), envir = .GlobalEnv)
stopifnot(as.character(packageVersion("cloudweaveR")) == cfg[["Version"]])
cloudweaveR:::pointnext_native_load()
proof <- cloudweaveR:::pointnext_gpu_check()
stopifnot(proof$proof$forward, proof$proof$gradient, proof$point_operations, proof$convolution_backward)
for (family in c("forest_tls_mls", "wui_als")) {
  model <- cloudweaver_load_model(file.path(root, "models", family, "best.pt"), device = "cuda")
  stopifnot(identical(model$config$family, family))
  if (family == "wui_als") stopifnot(identical(model$config$feature_schema$names, c("X","Y","Z")))
  model$eval()
  xyz <- torch::torch_randn(c(1,256,3),device='cuda')
  features <- torch::torch_randn(c(1,model$config$in_channels,256),device='cuda')
  output <- torch::with_no_grad(model(xyz,features))
  stopifnot(identical(as.integer(output$size()),c(1L,length(model$config$classes),256L)),
            as.logical(output$isfinite()$all()$item()))
  message('Verified ',family,' checkpoint and CUDA forward pass.')
  rm(model,xyz,features,output);gc()
}
for (name in c("segment-files.R", "inventory-file.R"))
  stopifnot(file.copy(file.path(index, name), root, overwrite=TRUE))
writeLines(activation, file.path(root, "activate.R"))
receipt <- list(version=cfg[['Version']],R=R.version.string,
  torch=as.character(packageVersion('torch')),runtime=runtime,
  libtorch=trimws(readLines(file.path(runtime,'build-version'))),
  package_library=lib,dependency_library=deps,root=root,gpu=proof,
  models=stats::setNames(lapply(c('forest_tls_mls','wui_als'),function(family)
    list(path=file.path(root,'models',family,'best.pt'),
      sha256=unname(tools::sha256sum(file.path(root,'models',family,'best.pt'))),cuda_forward=TRUE)),
    c('forest_tls_mls','wui_als')),time=format(Sys.time(),tz='UTC',usetz=TRUE))
saveRDS(receipt,file.path(root,'installation.rds'))
jsonlite::write_json(receipt,file.path(root,'installation.json'),pretty=TRUE,auto_unbox=TRUE)
# Stable entry point changes only after every component and GPU check passed.
stable <- file.path(base,'activate.R')
pending <- tempfile('.activation-',base)
writeLines(sprintf('source(%s)',paste(deparse(file.path(root,'activate.R')),collapse='')),pending)
if(!file.copy(pending,stable,overwrite=TRUE))stop('Cannot write stable activation: ',stable)
unlink(pending)
writeLines(c('# Start a fresh R session, then source this file.',
  sprintf('source(%s)',paste(deparse(file.path(root,'activate.R')),collapse='')),
  'forest_checkpoint <- Sys.getenv("CLOUDWEAVER_FOREST_MODEL")',
  'wui_checkpoint <- Sys.getenv("CLOUDWEAVER_WUI_MODEL")',
  '# Use forest_checkpoint with semantic registration or segment_lidar().'),file.path(root,'quickstart.R'))
message("Ready. In a fresh R session: source(", deparse(stable), ")")
message('Installation receipt: ',file.path(root,'installation.json'))
