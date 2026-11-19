# cloudweaverR 0.3.1: edit these paths and Source in RStudio, or use Rscript.
mls_tls_laz <- NULL # e.g. "D:/lidar/forest.laz"
als_laz <- NULL     # e.g. "D:/lidar/airborne.laz"
output_directory <- "segmentations"

segment_laz_files <- function(
    mls_tls = NULL, als = NULL, output_dir = "segmentations",
    installation_dir = Sys.getenv("CLOUDWEAVER_HOME", file.path(
      Sys.getenv("LOCALAPPDATA"), "cloudweaverR", "0.3.1")),
    models_dir = file.path(installation_dir, "models"), device = "cuda",
    threads = 8L, forest_batch_size = 8L, als_batch_size = 2L,
    max_points = 120000000, als_intensity_encoding = "uint16") {
  inputs <- list(forest_tls_mls = mls_tls, wui_als = als)
  inputs <- inputs[!vapply(inputs, is.null, logical(1))]
  if (!length(inputs)) stop("Supply mls_tls and/or als.")
  for (x in inputs) if (length(x) != 1L || is.na(x) || !file.exists(x) ||
                       !grepl("[.]la[sz]$", x, ignore.case=TRUE))
    stop("Each input must be an existing LAS or LAZ file: ", x)
  if (!grepl("^(cpu|cuda(:[0-9]+)?)$", device)) stop("Invalid device.")
  for (x in list(threads, forest_batch_size, als_batch_size, max_points))
    if (length(x)!=1L || !is.finite(x) || x<1 || x!=floor(x)) stop("Counts must be positive integers.")
  if (!als_intensity_encoding %in% c("uint16", "uint8"))
    stop("als_intensity_encoding must be uint16 or uint8; no range is inferred.")
  private_library <- file.path(installation_dir, "library")
  runtime <- file.path(installation_dir, "torch-runtime")
  if (dir.exists(private_library)) {
    if ("torch" %in% loadedNamespaces() && dir.exists(runtime) &&
        normalizePath(torch::torch_install_path(), winslash="/", mustWork=FALSE) !=
        normalizePath(runtime, winslash="/", mustWork=FALSE))
      stop("Restart R before using this installation: another Torch runtime is already loaded.")
    .libPaths(c(private_library, .libPaths()))
    # Torch verifies its runtime in a fresh R subprocess; propagate the private
    # library there as well as in this R session.
    Sys.setenv(R_LIBS=paste(.libPaths(),collapse=.Platform$path.sep),R_LIBS_USER=private_library)
    if (dir.exists(runtime)) Sys.setenv(TORCH_HOME=normalizePath(runtime,winslash="/"))
  }
  for (p in c("cloudweaverR", "torch", "lidR", "digest", "jsonlite"))
    if (!requireNamespace(p, quietly=TRUE)) stop("Run Cloudweaver-Setup.exe install first; missing ",p)
  if (utils::packageVersion("cloudweaverR") < "0.3.1") stop("Install cloudweaverR 0.3.1 or newer.")
  cloudweaverR::pointnext_native_load()
  if (startsWith(device,"cuda") && !torch::cuda_is_available())
    stop("CUDA is unavailable. Run the installer GPU check or explicitly select device='cpu'.")
  inputs <- lapply(inputs, normalizePath, winslash="/", mustWork=TRUE)
  output_dir <- normalizePath(output_dir, winslash="/", mustWork=FALSE)
  summary_path <- file.path(output_dir, "segmentation-summary.csv")
  if (file.exists(summary_path)) stop("Choose a new output directory; summary already exists: ",summary_path)
  jobs <- lapply(names(inputs), function(family) {
    checkpoint <- file.path(models_dir, family, "best.pt")
    if (!file.exists(checkpoint)) stop("Missing bundled model: ",checkpoint)
    folder <- file.path(output_dir, family)
    stem <- tools::file_path_sans_ext(basename(inputs[[family]]))
    output <- file.path(folder,paste0(stem,"_semantic.laz"))
    if (file.exists(output)) stop("Refusing to overwrite: ",output)
    list(family=family,input=inputs[[family]],checkpoint=checkpoint,
         folder=folder,output=output,work=file.path(folder,paste0(stem,"_work")))
  })
  records <- list()
  for (job in jobs) {
    started <- proc.time()[["elapsed"]]
    model <- cloudweaverR::cloudweaver_load_model(job$checkpoint,device=device)
    if (!identical(model$config$family,job$family)) stop("Wrong model family in ",job$checkpoint)
    if (job$family=="wui_als") {
      # Declare the sensor encoding explicitly; do not rescale the original LAS Intensity field.
      model$config$feature_schema$intensity <- cloudweaverR::cloudweaver_intensity_contract(als_intensity_encoding)
    }
    loaded <- proc.time()[["elapsed"]]
    dir.create(job$folder,recursive=TRUE,showWarnings=FALSE)
    message("Segmenting ",job$family,": ",job$input)
    result <- cloudweaverR::cloudweaver_predict_file(
      job$input,model,output=job$output,work_dir=job$work,
      threads=as.integer(threads),max_points=max_points,
      batch_size=as.integer(if(job$family=="forest_tls_mls")forest_batch_size else als_batch_size))
    finished <- proc.time()[["elapsed"]]
    stopifnot(all(result@data$pred_label %in% model$config$classes),
              "pred_conf" %in% names(result@data),
              all(is.finite(result@data$pred_conf)),
              all(result@data$pred_conf>=0 & result@data$pred_conf<=1.00001))
    spec <- cloudweaverR::cloudweaver_model_spec(job$family)
    legend <- data.frame(code=unname(spec$classes),name=names(spec$classes))
    stopifnot(identical(as.integer(legend$code),as.integer(model$config$classes)))
    legend$points <- as.numeric(table(factor(result@data$pred_label,levels=legend$code)))
    utils::write.csv(legend,file.path(job$folder,"class-legend-and-counts.csv"),row.names=FALSE)
    record <- data.frame(family=job$family,input=job$input,output=job$output,
      points=nrow(result@data),model_load_seconds=loaded-started,
      processing_seconds=finished-loaded,total_seconds=finished-started)
    records[[length(records)+1L]] <- record
    metadata <- list(summary=record,checkpoint=normalizePath(job$checkpoint,winslash="/"),
      checkpoint_sha256=digest::digest(file=job$checkpoint,algo="sha256"),
      package=as.character(utils::packageVersion("cloudweaverR")),device=device,
      intensity=if(job$family=="wui_als")model$config$feature_schema$intensity else NULL,
      inference_contract=model$config$inference_contract,classes=legend,
      timing_definition="Wall seconds. Processing includes LAS/LAZ I/O, preprocessing, features, prediction and export; model loading is reported separately.")
    jsonlite::write_json(metadata,paste0(job$output,".json"),auto_unbox=TRUE,pretty=TRUE,digits=16)
    # Keep a useful summary even if a later file fails.
    utils::write.csv(do.call(rbind,records),summary_path,row.names=FALSE)
    message("Wrote ",job$output," (",round(record$processing_seconds,1)," seconds)")
    rm(result,model);gc()
    if(startsWith(device,"cuda"))torch::cuda_empty_cache()
  }
  invisible(do.call(rbind,records))
}

segment_cli <- function(args=commandArgs(trailingOnly=TRUE)) {
  if (!length(args) || "--help" %in% args) {
    cat('Usage: Rscript segment-files.R --mls="D:/forest.laz" --als="D:/airborne.laz" --output="D:/results"\n',
        'Either input is optional. Options: --install-dir=PATH --models=PATH --device=cuda|cpu\n',
        '--threads=8 --forest-batch=8 --als-batch=2 --max-points=120000000 --als-intensity=uint16|uint8\n',sep='')
    return(invisible(NULL))
  }
  keys <- c(mls="mls_tls",als="als",output="output_dir","install-dir"="installation_dir",
            models="models_dir",device="device",threads="threads","forest-batch"="forest_batch_size",
            "als-batch"="als_batch_size","max-points"="max_points","als-intensity"="als_intensity_encoding")
  values <- list()
  for (arg in args) {
    if (!grepl('^--[^=]+=',arg)) stop('Use --name=value: ',arg)
    name <- sub('^--([^=]+)=.*','\\1',arg)
    if (!name %in% names(keys) || keys[[name]] %in% names(values)) stop('Unknown or repeated option: ',name)
    value <- sub('^--[^=]+=','',arg)
    if(name %in% c('threads','forest-batch','als-batch','max-points'))value<-as.numeric(value)
    values[[keys[[name]]]] <- value
  }
  do.call(segment_laz_files,values)
}

if (!is.null(mls_tls_laz) || !is.null(als_laz)) {
  segment_laz_files(mls_tls=mls_tls_laz,als=als_laz,output_dir=output_directory)
} else if (sys.nframe()==0L) segment_cli()
