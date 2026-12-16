# Base R so the Windows installer can configure TORCH_HOME before torch loads.
cw_index <- function(directory, component) {
  index <- utils::read.delim(file.path(directory, paste0(component, ".tsv")),
                            quote = "", colClasses = "character", check.names = FALSE)
  stopifnot(nrow(index) > 0L, !anyDuplicated(index$path),
            all(grepl("^[a-zA-Z0-9_.-]+$", index$asset)),
            all(grepl("^[a-f0-9]{64}$", index$sha256)),
            all(grepl("^[a-f0-9]{64}$", index$archive_sha)),
            !any(grepl("(^/|:|\\\\|(^|/)\\.\\.(/|$))", index$path)))
  index
}

cw_matches <- function(root, index) {
  paths <- file.path(root, index$path)
  ok <- file.exists(paths) & file.size(paths) == as.numeric(index$size)
  if (any(ok)) ok[ok] <- unname(tools::sha256sum(paths[ok])) == index$sha256[ok]
  ok
}

cw_asset <- function(name, target, source, tag) {
  previous <- options(timeout = max(7200, getOption("timeout")))
  on.exit(options(previous), add = TRUE)
  bundled <- getOption("cloudweaver.setup.assets", "")
  if (nzchar(bundled) && file.exists(file.path(bundled, name))) source <- bundled
  local <- file.path(source, name)
  if (nzchar(source) && file.exists(local)) {
    if (!file.copy(local, target)) stop("Cannot read ", local)
  } else if (startsWith(source, "https://")) {
    status <- utils::download.file(paste0(sub("/$", "", source), "/", name), target, mode = "wb")
    if (status != 0L) stop("Mirror download failed: ", name)
  } else if (nzchar(source)) {
    stop("Component missing from offline mirror: ", local)
  } else {
    public_url <- sprintf("https://github.com/bi0m3trics/cloudweaveR/releases/download/%s/%s",tag,name)
    downloaded <- tryCatch(suppressWarnings(utils::download.file(public_url,target,mode="wb",quiet=TRUE)) == 0L,
                           error=function(e)FALSE)
    if (downloaded) return(invisible(target))
    gh <- Sys.which("gh")
    if (!nzchar(gh)) stop("Release asset unavailable. Supply the offline assets, an HTTPS mirror, or authenticated GitHub CLI.")
    status <- system2(gh, c("release", "download", tag, "--repo", "bi0m3trics/cloudweaveR",
                            "--pattern", name, "--clobber", "--output", shQuote(target)))
    if (status != 0L) stop("Could not retrieve ", name, " from release ", tag)
  }
}

cw_dir <- function(path) {
  if (!dir.exists(path) && !dir.create(path, recursive = TRUE, showWarnings = FALSE) && !dir.exists(path))
    stop("Cannot create ", path)
}

cw_install_component <- function(index, dest, candidates, source, tag) {
  cw_dir(dirname(dest))
  lock <- paste0(dest, ".install-lock")
  if (!dir.create(lock, showWarnings = FALSE))
    stop("Another installer owns ", lock, ". If a previous installer crashed, close it and remove this lock directory.")
  on.exit(unlink(lock, recursive = TRUE), add = TRUE)
  if (dir.exists(dest) && all(cw_matches(dest, index))) {
    message("Reusing verified ", dest)
    return(dest)
  }
  stage <- tempfile(".stage-", dirname(dest))
  cw_dir(stage)
  on.exit(unlink(stage, recursive = TRUE), add = TRUE)
  needed <- rep(TRUE, nrow(index))
  for (where in unique(c(dest, candidates))) {
    if (!any(needed) || !dir.exists(where)) next
    ids <- which(needed)
    reuse <- ids[cw_matches(where, index[ids, , drop = FALSE])]
    if (!length(reuse)) next
    from <- file.path(where, index$path[reuse])
    to <- file.path(stage, index$path[reuse])
    for (folder in unique(dirname(to))) cw_dir(folder)
    if (!all(file.copy(from, to))) stop("Could not stage reusable files from ", where)
    needed[reuse] <- FALSE
  }
  for (asset in unique(index$asset[needed])) {
    rows <- index[index$asset == asset, , drop = FALSE]
    archive <- tempfile(fileext = ".zip")
    tryCatch({
      message("Fetching ", asset)
      cw_asset(asset, archive, source, tag)
      if (!identical(unname(tools::sha256sum(archive)), unique(rows$archive_sha)))
        stop("Archive checksum mismatch: ", asset)
      entries <- utils::unzip(archive,list=TRUE)$Name
      if (any(grepl("(^/|:|\\\\|(^|/)\\.\\.(/|$))",entries)) ||
          !setequal(entries[!endsWith(entries,"/")],rows$path))
        stop("Archive contents differ from the component index: ",asset)
      utils::unzip(archive,exdir=stage)
    }, finally = unlink(archive))
  }
  if (!all(cw_matches(stage, index))) stop("Verification failed for ", dest)
  old <- tempfile(".previous-", dirname(dest))
  had_old <- dir.exists(dest)
  if (had_old && !file.rename(dest, old)) stop("Close sessions using ", dest, " and retry repair.")
  if (!file.rename(stage, dest)) {
    if (had_old && !file.rename(old, dest)) stop("Restore ", old, " to ", dest)
    stop("Could not publish ", dest)
  }
  if (had_old) unlink(old, recursive = TRUE)
  dest
}

cw_base <- function() Sys.getenv("CLOUDWEAVER_INSTALL_ROOT",
                                 file.path(Sys.getenv("LOCALAPPDATA"), "cloudweaveR"))

# Generate activation only from installed destinations, never maintainer paths.
cw_activation <- function(root, lib, deps, runtime) {
  quote_path <- function(path)paste(deparse(path),collapse='')
  values <- c(CUDA='12.8',TORCH_INSTALL='0',TORCH_HOME=runtime,
    CLOUDWEAVER_HOME=root,
    CLOUDWEAVER_NATIVE_DLL=file.path(lib,'cloudweaveR','native','win-x64','pointnext_native.dll'),
    CLOUDWEAVER_FOREST_MODEL=file.path(root,'models','forest_tls_mls','best.pt'),
    CLOUDWEAVER_WUI_MODEL=file.path(root,'models','wui_als','best.pt'))
  c('# Generated by verified cloudweaveR setup. Source before loading packages.',
    sprintf('if ("cloudweaveR" %%in%% loadedNamespaces() && !identical(normalizePath(find.package("cloudweaveR"), winslash="/"), normalizePath(%s, winslash="/"))) stop("Restart R before activating this cloudweaveR installation; another package copy is loaded.")',quote_path(file.path(lib,'cloudweaveR'))),
    sprintf('if ("torch" %%in%% loadedNamespaces() && !identical(normalizePath(torch::torch_install_path(), winslash="/", mustWork=FALSE), normalizePath(%s, winslash="/"))) stop("Restart R and source this activation script before loading torch.")',quote_path(runtime)),
    sprintf('.libPaths(c(%s, %s, .libPaths()))',quote_path(lib),quote_path(deps)),
    paste0('Sys.setenv(',paste(paste0(names(values),'=',vapply(values,quote_path,character(1))),collapse=', '),')'),
    'Sys.setenv(R_LIBS=paste(.libPaths(),collapse=.Platform$path.sep))',
    'if (!all(file.exists(Sys.getenv(c("CLOUDWEAVER_NATIVE_DLL","CLOUDWEAVER_FOREST_MODEL","CLOUDWEAVER_WUI_MODEL"))))) stop("This installation is incomplete or was moved. Run cloudweaveR Setup repair.")',
    'library(cloudweaveR)')
}

cw_release <- function(directory) {
  cfg <- read.dcf(file.path(directory, "release.dcf"))[1L, ]
  series <- paste(R.version$major, strsplit(R.version$minor, ".", fixed = TRUE)[[1L]][1L], sep = ".")
  if (.Platform$OS.type != "windows" || R.version$arch != "x86_64" || cfg[["R-Series"]] != series)
    stop("This release requires Windows x64 R ", cfg[["R-Series"]], ".x")
  cfg
}

cw_shared <- function(directory, kind, base, legacy, source) {
  roots <- unique(c(base, file.path(Sys.getenv("LOCALAPPDATA"), "cloudweaverR")))
  previous_shared <- unlist(lapply(roots, function(root)
    list.dirs(file.path(root, "shared", kind), recursive = FALSE, full.names = TRUE)),
    use.names = FALSE)
  legacy <- unique(c(legacy, previous_shared))
  index <- cw_index(directory, kind)
  key <- unname(tools::sha256sum(file.path(directory, paste0(kind, ".tsv"))))
  dest <- file.path(base, "shared", kind, key)
  cw_install_component(index, dest, legacy, source, cw_release(directory)[["Tag"]])
}

cloudweaver_install_runtime <- function(directory = system.file("windows", package = "cloudweaveR"),
                                       source = Sys.getenv("CLOUDWEAVER_ASSET_SOURCE"),
                                       base = cw_base(), installed_torch = character()) {
  Sys.setenv(CUDA="12.8",TORCH_INSTALL="0")
  cfg <- cw_release(directory)
  pkg <- read.dcf(file.path(find.package("torch"), "DESCRIPTION"), fields = "Version")[1L, 1L]
  if (pkg != cfg[["Torch"]]) stop("This runtime requires R torch ", cfg[["Torch"]], ".")
  versions <- unique(c(list.dirs(base, recursive = FALSE, full.names = TRUE),
    list.dirs(file.path(Sys.getenv("LOCALAPPDATA"), "cloudweaverR"),
              recursive = FALSE, full.names = TRUE)))
  candidates <- unique(c(Sys.getenv("TORCH_HOME"), installed_torch, file.path(.libPaths(), "torch"),
    file.path(versions, "torch-runtime"),
    unlist(lapply(unique(c(base, file.path(Sys.getenv("LOCALAPPDATA"), "cloudweaverR"))),
      function(root) list.dirs(file.path(root, "shared", "runtime"), recursive = FALSE)))))
  # A separate process prevents a rejected Lantern DLL from remaining loaded.
  probe <- tempfile(fileext = ".R")
  on.exit(unlink(probe), add = TRUE)
  writeLines(c('args <- commandArgs(TRUE)', 'Sys.setenv(TORCH_HOME=args[1], TORCH_INSTALL="0")',
    'Sys.unsetenv(c("CLOUDWEAVER_NATIVE_DLL","POINTNEXT_NATIVE_DLL"))',
    '.libPaths(args[-1])', 'Sys.setenv(R_LIBS=paste(.libPaths(), collapse=.Platform$path.sep))', 'cloudweaveR:::pointnext_native_load()',
    'x <- cloudweaveR:::pointnext_gpu_check()',
    'stopifnot(x$proof$forward, x$proof$gradient, x$point_operations, x$convolution_backward)',
    'message("Verified CUDA ", x$compute_capability, " (", x$kernel_coverage, ")")'), probe)
  for (candidate in candidates[nzchar(candidates)]) {
    if (!all(file.exists(file.path(candidate, c("build-version","lib/lantern.dll","lib/torch_cuda.dll"))))) next
    message("Testing existing R torch runtime: ", candidate)
    status <- system2(file.path(R.home("bin"), "Rscript.exe"),
                      c("--vanilla", shQuote(c(probe, candidate, .libPaths()))))
    if (status == 0L) {
      runtime <- normalizePath(candidate, winslash = "/")
      Sys.setenv(TORCH_HOME = runtime)
      message("Reusing compatible GPU runtime in place: ", runtime)
      return(invisible(runtime))
    }
  }
  runtime <- cw_shared(directory, "runtime", base,
                       c(Sys.getenv("TORCH_HOME"), file.path(versions, "torch-runtime"),
                         list.dirs(file.path(base, "shared", "runtime"), recursive = FALSE)), source)
  Sys.setenv(TORCH_HOME = runtime)
  invisible(runtime)
}
