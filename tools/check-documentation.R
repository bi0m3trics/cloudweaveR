# Run from the source root. Base R only; no downloads or installed package needed.
description <- read.dcf('DESCRIPTION')[1L,]
version <- unname(description[['Version']])
release <- read.dcf('inst/windows/release.dcf')[1L,]
cff <- readLines('CITATION.cff',warn=FALSE,encoding='UTF-8')
stopifnot(identical(unname(release[['Version']]),version),
 identical(unname(release[['Tag']]),paste0('v',version)),
 identical(sub('^version: *','',grep('^version:',cff,value=TRUE)),version))
markdown <- c(list.files('.',pattern='[.]md$',full.names=TRUE),
 unlist(lapply(c('docs','examples','installer/windows','tools/upstream','inst/validation'),
 function(d)list.files(d,pattern='[.]md$',recursive=TRUE,full.names=TRUE))))
broken <- character()
for(file in markdown) {
 text <- paste(readLines(file,warn=FALSE,encoding='UTF-8'),collapse='\n')
 links <- regmatches(text,gregexpr('\\]\\([^\n)]*\\)',text,perl=TRUE))[[1L]]
 links <- sub('^\\]\\(','',sub('\\)$','',links))
 images <- regmatches(text,gregexpr('src="[^"]+"',text,perl=TRUE))[[1L]]
 images <- sub('^src="','',sub('"$','',images))
 for(target in c(links,images)) {
  target <- sub('^<([^>]+)>$','\\1',target)
  if(!nzchar(target)||startsWith(target,'#')||grepl('^[[:alpha:]][[:alnum:]+.-]*:',target))next
  target <- sub('[#?].*$','',target)
  if(!file.exists(file.path(dirname(file),utils::URLdecode(target))))
   broken <- c(broken,paste(file,'->',target))
 }
}
if(length(broken))stop('Broken local documentation links:\n',paste(broken,collapse='\n'))
rd <- list.files('man',pattern='[.]Rd$',full.names=TRUE)
invisible(lapply(rd,tools::parse_Rd))
r <- c(list.files('R',pattern='[.]R$',full.names=TRUE),
 list.files('examples',pattern='[.]R$',full.names=TRUE))
invisible(lapply(r,parse))
citation <- utils::readCitationFile('inst/CITATION',meta=as.list(description))
stopifnot(length(citation)>0L)
cat('PASS:',length(markdown),'Markdown files/local links,',length(rd),'Rd files,',
 length(r),'R/example syntax checks, citation and version',version,'metadata.\n')
