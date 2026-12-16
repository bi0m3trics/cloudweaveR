# cloudweaveR 0.3.9: edit these paths and Source in RStudio, or use Rscript.
mls_tls_laz <- NULL # e.g. file.path("examples","LO-1-C - Cloud.laz") after lo1_inputs()
als_laz <- NULL     # e.g. "D:/lidar/airborne.laz"
output_directory <- "segmentations"

segment_laz_files <- function(
    mls_tls = NULL, als = NULL, output_dir = "segmentations",
    installation_dir = Sys.getenv("CLOUDWEAVER_HOME", file.path(
      Sys.getenv("LOCALAPPDATA"), "cloudweaveR", "0.3.9")),
    models_dir = file.path(installation_dir, "models"), device = "cuda",
    threads = 8L, forest_batch_size = 16L, als_batch_size = 2L,
    max_points = 120000000, als_intensity_encoding = NULL, ivf = FALSE) {
  if(!is.logical(ivf)||length(ivf)!=1L||is.na(ivf))stop('ivf must be TRUE or FALSE')
  inputs <- list(forest_tls_mls = mls_tls, wui_als = als)
  inputs <- inputs[!vapply(inputs, is.null, logical(1))]
  if (!length(inputs)) stop("Supply mls_tls and/or als.")
  for (x in inputs) if (length(x) != 1L || is.na(x) || !file.exists(x) ||
                       !grepl("[.](las|laz|ptx|txt|ply|pcd)$", x, ignore.case=TRUE))
    stop("Each input must be an existing LAS, LAZ, PTX, TXT, PLY or PCD file: ", x)
  if (!grepl("^(cpu|cuda(:[0-9]+)?)$", device)) stop("Invalid device.")
  for (x in list(threads, forest_batch_size, als_batch_size, max_points))
    if (length(x)!=1L || !is.finite(x) || x<1 || x!=floor(x)) stop("Counts must be positive integers.")
  if (!is.null(als_intensity_encoding) && !als_intensity_encoding %in% c("uint16", "uint8"))
    stop("als_intensity_encoding must be uint16 or uint8; no range is inferred.")
  activation <- file.path(installation_dir, "activate.R")
  if (file.exists(activation)) source(activation)
  for (p in c("cloudweaveR", "torch", "lidR", "digest", "jsonlite"))
    if (!requireNamespace(p, quietly=TRUE)) stop("Run cloudweaveR-Setup.exe install first; missing ",p)
  if (utils::packageVersion("cloudweaveR") < "0.3.9") stop("Install cloudweaveR 0.3.9 or newer.")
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
    model <- cloudweaveR::cloudweaver_load_model(job$checkpoint,device=device)
    if (!identical(model$config$family,job$family)) stop("Wrong model family in ",job$checkpoint)
    uses_intensity <- "IntensityNormalized" %in% model$config$feature_schema$names
    if (uses_intensity && !is.null(als_intensity_encoding)) {
      # Declare the sensor encoding explicitly; do not rescale the original LAS Intensity field.
      model$config$feature_schema$intensity <- cloudweaveR::cloudweaver_intensity_contract(als_intensity_encoding)
    }
    loaded <- proc.time()[["elapsed"]]
    dir.create(job$folder,recursive=TRUE,showWarnings=FALSE)
    message("Segmenting ",job$family,": ",job$input)
    result <- cloudweaveR::segment_lidar(
      job$input,model,output=job$output,work_dir=job$work,
      threads=as.integer(threads),max_points=max_points,
      ivf=if(job$family=="forest_tls_mls")ivf else FALSE,
      batch_size=as.integer(if(job$family=="forest_tls_mls")forest_batch_size else als_batch_size))
    finished <- proc.time()[["elapsed"]]
    stopifnot(all(result@data$pred_label %in% model$config$classes),
              "pred_conf" %in% names(result@data),
              all(is.finite(result@data$pred_conf)),
              all(result@data$pred_conf>=0 & result@data$pred_conf<=1.00001))
    spec <- cloudweaveR::cloudweaver_model_spec(job$family)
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
      package=as.character(utils::packageVersion("cloudweaveR")),device=device,
      ivf=if(job$family=="forest_tls_mls")ivf else FALSE,
      intensity=if(uses_intensity)model$config$feature_schema$intensity else NULL,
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
    cat('Usage (repo root): Rscript examples/segment-files.R --mls="examples/LO-1-C - Cloud.laz" --output="results/LO-1"\n',
        'For LO-1, first source examples/lo1-common.R and call lo1_inputs(). ALS inputs require an ALS cloud.\n',
        'Either input is optional. Options: --install-dir=PATH --models=PATH --device=cuda|cpu\n',
        '--threads=8 --forest-batch=16 --als-batch=2 --max-points=120000000 --ivf=FALSE [--als-intensity=uint16|uint8 (custom intensity models only)]\n',sep='')
    return(invisible(NULL))
  }
  keys <- c(mls="mls_tls",als="als",output="output_dir","install-dir"="installation_dir",
            models="models_dir",device="device",threads="threads","forest-batch"="forest_batch_size",
            "als-batch"="als_batch_size","max-points"="max_points","als-intensity"="als_intensity_encoding",ivf="ivf")
  values <- list()
  for (arg in args) {
    if (!grepl('^--[^=]+=',arg)) stop('Use --name=value: ',arg)
    name <- sub('^--([^=]+)=.*','\\1',arg)
    if (!name %in% names(keys) || keys[[name]] %in% names(values)) stop('Unknown or repeated option: ',name)
    value <- sub('^--[^=]+=','',arg)
    if(name %in% c('threads','forest-batch','als-batch','max-points'))value<-as.numeric(value)
    if(name=='ivf') {
      if(!tolower(value)%in%c('true','false'))stop('--ivf must be TRUE or FALSE')
      value<-tolower(value)=='true'
    }
    values[[keys[[name]]]] <- value
  }
  do.call(segment_laz_files,values)
}

if (!is.null(mls_tls_laz) || !is.null(als_laz)) {
  segment_laz_files(mls_tls=mls_tls_laz,als=als_laz,output_dir=output_directory)
} else if (sys.nframe()==0L) segment_cli()
