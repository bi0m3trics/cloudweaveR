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
  local <- file.path(source, name)
  if (file.exists(local)) {
    if (!file.copy(local, target)) stop("Cannot read ", local)
  } else if (startsWith(source, "https://")) {
    utils::download.file(paste0(sub("/$", "", source), "/", name), target, mode = "wb")
  } else if (nzchar(source)) {
    stop("Component missing from offline mirror: ", local)
  } else {
    gh <- Sys.which("gh")
    if (!nzchar(gh)) stop("For this private release, authenticate GitHub CLI (gh auth login), or supply a component mirror.")
    status <- system2(gh, c("release", "download", tag, "--repo", "bi0m3trics/cloudweaveR",
                            "--pattern", name, "--output", shQuote(target)))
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
      utils::unzip(archive, files = rows$path, exdir = stage)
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
                                 file.path(Sys.getenv("LOCALAPPDATA"), "cloudweaverR"))

cw_release <- function(directory) {
  cfg <- read.dcf(file.path(directory, "release.dcf"))[1L, ]
  series <- paste(R.version$major, strsplit(R.version$minor, ".", fixed = TRUE)[[1L]][1L], sep = ".")
  if (.Platform$OS.type != "windows" || R.version$arch != "x86_64" || cfg[["R-Series"]] != series)
    stop("This release requires Windows x64 R ", cfg[["R-Series"]], ".x")
  cfg
}

cw_shared <- function(directory, kind, base, legacy, source) {
  index <- cw_index(directory, kind)
  key <- unname(tools::sha256sum(file.path(directory, paste0(kind, ".tsv"))))
  dest <- file.path(base, "shared", kind, key)
  cw_install_component(index, dest, legacy, source, cw_release(directory)[["Tag"]])
}

cloudweaver_install_runtime <- function(directory = system.file("windows", package = "cloudweaverR"),
                                       source = Sys.getenv("CLOUDWEAVER_ASSET_SOURCE"),
                                       base = cw_base()) {
  cfg <- cw_release(directory)
  pkg <- read.dcf(file.path(find.package("torch"), "DESCRIPTION"), fields = "Version")[1L, 1L]
  if (pkg != cfg[["Torch"]]) stop("This runtime requires R torch ", cfg[["Torch"]], ".")
  versions <- list.dirs(base, recursive = FALSE, full.names = TRUE)
  runtime <- cw_shared(directory, "runtime", base,
                       c(Sys.getenv("TORCH_HOME"), file.path(versions, "torch-runtime"),
                         list.dirs(file.path(base, "shared", "runtime"), recursive = FALSE)), source)
  Sys.setenv(TORCH_HOME = runtime)
  invisible(runtime)
}


