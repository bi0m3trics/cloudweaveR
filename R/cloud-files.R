# File adapters for the public prediction, inventory, view and registration paths.
.cw_input_ext <- function(path) {
  ext <- tolower(tools::file_ext(path))
  if (any(!ext %in% c("las", "laz", "ptx", "txt", "ply", "pcd")))
    stop("Supported input formats are LAS, LAZ, PTX, TXT, PLY and PCD.")
  ext
}

.cw_cloudcompare <- function() {
  exe <- Sys.getenv("CLOUDCOMPARE_EXE")
  if (!nzchar(exe)) {
    candidates <- c(unname(Sys.which("CloudCompare")),
                    file.path(Sys.getenv("ProgramFiles"), "CloudCompare", "CloudCompare.exe"))
    exe <- candidates[nzchar(candidates) & file.exists(candidates)][1L]
  }
  if (is.na(exe) || !file.exists(exe)) stop("Install CloudCompare or set CLOUDCOMPARE_EXE to its executable.")
  normalizePath(exe, winslash="/")
}

.cw_run_cc <- function(exe, work, args, expected) {
  # Relative output filenames also work with CloudCompare builds that split FILE paths at spaces.
  old <- setwd(work)
  on.exit(setwd(old))
  messages <- suppressWarnings(system2(exe, shQuote(c("-SILENT", "-AUTO_SAVE", "OFF", args)),
                                       stdout=TRUE, stderr=TRUE))
  if (!is.null(attr(messages,"status")) || !file.exists(expected) || file.size(expected)==0)
    stop("CloudCompare failed: ", paste(tail(messages,12), collapse="\n"))
}

.cw_read_cloud <- function(path) {
  ext <- .cw_input_ext(path)
  if (ext %in% c("las","laz")) return(lidR::readLAS(path))
  if (ext == "txt") {
    d <- data.table::fread(file=path, data.table=FALSE)
    if (identical(names(d),paste0("V",seq_len(ncol(d))))) {
      fields <- switch(as.character(ncol(d)),
        "3"=c("X","Y","Z"), "4"=c("X","Y","Z","Intensity"),
        "6"=c("X","Y","Z","R","G","B"), "7"=c("X","Y","Z","Intensity","R","G","B"))
      if (is.null(fields)) stop("Unknown headerless TXT layout. Use column names.")
      names(d) <- fields
    }
    known <- c("X","Y","Z","Intensity","Classification","R","G","B")
    names(d) <- sub("^//","",names(d))
    for (channel in c("red","green","blue"))
      names(d)[tolower(names(d))==channel] <- toupper(substr(channel,1,1))
    cols <- match(tolower(names(d)),tolower(known))
    if (anyNA(cols) || anyDuplicated(cols)) stop("Unknown or duplicate TXT fields. Use X Y Z and optional Intensity, Classification, R G B.")
    names(d) <- known[cols]
    if (!all(c("X","Y","Z") %in% names(d)) || !nrow(d) ||
        !all(vapply(d,function(v)is.numeric(v) && all(is.finite(v)),logical(1))))
      stop("TXT requires finite numeric coordinates and attributes.")
    rgb <- c("R","G","B") %in% names(d)
    if (any(rgb) && !all(rgb)) stop("TXT requires all three RGB columns together.")
    for (name in intersect(names(d),c("Intensity","Classification","R","G","B"))) {
      v <- d[[name]]
      limit <- if (name=="Classification") 31L else 65535L
      if (any(v<0 | v>limit | v!=floor(v))) stop("Invalid TXT LAS attribute: ",name)
      d[[name]] <- as.integer(v)
    }
    for (name in c("X","Y","Z")) d[[name]] <- as.double(d[[name]])
    if (!"Intensity" %in% names(d)) d$Intensity <- 0L
    if (!"Classification" %in% names(d)) d$Classification <- 0L
    return(lidR::LAS(d))
  }
  path <- normalizePath(path, winslash="/", mustWork=TRUE)
  work <- tempfile("cloudweaver-import-")
  dir.create(work)
  on.exit(unlink(work,recursive=TRUE))
  .cw_run_cc(.cw_cloudcompare(),work,c("-O","-GLOBAL_SHIFT","AUTO",path,"-MERGE_CLOUDS",
              "-C_EXPORT_FMT","LAS","-SAVE_CLOUDS","FILE","input.las"),"input.las")
  lidR::readLAS(file.path(work,"input.las"))
}
