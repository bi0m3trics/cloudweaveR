# Invoked in a clean R process by the Windows launcher.
args <- commandArgs(TRUE)
index <- normalizePath(args[1L], winslash = "/", mustWork = TRUE)
source(file.path(index, "runtime.R"))
cfg <- cw_release(index)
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
guard <- sprintf('if ("torch" %%in%% loadedNamespaces() && !identical(normalizePath(torch::torch_install_path(), winslash="/", mustWork=FALSE), normalizePath(%s, winslash="/"))) stop("Restart R and source this activation script before loading torch.")', deparse(runtime))
activation <- c(guard, sprintf(".libPaths(c(%s, %s, .libPaths()))", deparse(lib), deparse(deps)),
                sprintf("Sys.setenv(TORCH_HOME=%s, CLOUDWEAVER_HOME=%s)", deparse(runtime), deparse(root)),
                "Sys.setenv(R_LIBS=paste(.libPaths(),collapse=.Platform$path.sep))",
                "library(cloudweaveR)")
eval(parse(text = activation), envir = .GlobalEnv)
stopifnot(as.character(packageVersion("cloudweaveR")) == cfg[["Version"]])
cloudweaveR:::pointnext_native_load()
proof <- cloudweaveR:::pointnext_gpu_check()
stopifnot(proof$proof$forward, proof$proof$gradient, proof$point_operations, proof$convolution_backward)
for (family in c("forest_tls_mls", "wui_als")) {
  model <- cloudweaver_load_model(file.path(root, "models", family, "best.pt"), device = "cpu")
  stopifnot(identical(model$config$family, family))
  if (family == "wui_als") stopifnot(identical(model$config$feature_schema$names, c("X","Y","Z")))
}
for (name in c("segment-files.R", "inventory-file.R"))
  stopifnot(file.copy(file.path(index, name), root, overwrite=TRUE))
writeLines(activation, file.path(root, "activate.R"))
message("Ready. In a fresh R session: source(", deparse(file.path(root,"activate.R")), ")")
