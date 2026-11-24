source("inst/windows/runtime.R")
d <- tempfile()
dir.create(d)
dest <- file.path(d,"installed")
repo <- file.path(d,"assets")
dir.create(repo)
writeBin(as.raw(1:50), file.path(d,"example"))
owd <- setwd(d)
stopifnot(system2("tar.exe",c("-a","-cf",shQuote(file.path(repo,"asset.zip")),"example"))==0)
setwd(owd)
index <- data.frame(path="example",size=50,asset="asset.zip",
                    sha256=unname(tools::sha256sum(file.path(d,"example"))),
                    archive_sha=unname(tools::sha256sum(file.path(repo,"asset.zip"))))
cw_install_component(index,dest,character(),repo,"vtest")
cw_install_component(index,dest,character(),file.path(d,"no-network"),"vtest")
writeBin(raw(50),file.path(dest,"example"))
bad <- index
bad$archive_sha <- paste(rep("0",64),collapse="")
stopifnot(inherits(try(cw_install_component(bad,dest,character(),repo,"vtest"),silent=TRUE),"try-error"))
cw_install_component(index,dest,character(),repo,"vtest")
stopifnot(all(cw_matches(dest,index)))


