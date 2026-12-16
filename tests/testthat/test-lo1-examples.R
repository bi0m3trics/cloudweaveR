lo1_helper <- function() {
  env<-new.env(parent=globalenv())
  sys.source(test_path('..','..','examples','lo1-common.R'),envir=env)
  env
}

test_that('LO-1 checkpoint discovery supports source users and explicit selection', {
  env<-lo1_helper()
  old<-Sys.getenv(c('CLOUDWEAVER_HOME','CLOUDWEAVER_FOREST_MODEL'),unset=NA_character_)
  on.exit({
    for(name in names(old))if(is.na(old[[name]]))Sys.unsetenv(name)else
      do.call(Sys.setenv,stats::setNames(list(old[[name]]),name))
  })
  Sys.unsetenv(c('CLOUDWEAVER_HOME','CLOUDWEAVER_FOREST_MODEL'))
  root<-tempfile();dir.create(root)
  expect_error(env$lo1_forest_model(root),'Source installation does not include weights')
  checkpoint<-file.path(root,'models','forest_tls_mls','best.pt')
  dir.create(dirname(checkpoint),recursive=TRUE);file.create(checkpoint)
  expected<-normalizePath(checkpoint,winslash='/')
  expect_identical(env$lo1_forest_model(root),expected)
  Sys.setenv(CLOUDWEAVER_HOME=root)
  expect_identical(env$lo1_forest_model(tempfile()),expected)
  explicit<-tempfile(fileext='.pt');file.create(explicit)
  Sys.setenv(CLOUDWEAVER_FOREST_MODEL=explicit)
  expect_identical(env$lo1_forest_model(root),normalizePath(explicit,winslash='/'))
  Sys.setenv(CLOUDWEAVER_FOREST_MODEL=tempfile())
  expect_error(env$lo1_forest_model(root),'does not identify a checkpoint')
  for(script in c('register-lo1-semantic.R','segment-lo1.R','inventory-lo1.R')) {
    expressions<-parse(test_path('..','..','examples',script))
    definition<-Filter(function(x)is.call(x)&&identical(x[[1]],as.name('<-'))&&
      startsWith(as.character(x[[2]]),'run_lo1_'),as.list(expressions))
    expect_length(definition,1L);eval(definition[[1]],env)
    env$lo1_require<-function()NULL
    run<-get(as.character(definition[[1]][[2]]),env)
    output<-tempfile()
    expect_error(run(root=root,output_dir=output),'does not identify a checkpoint')
    expect_false(dir.exists(output))
    expect_error(run(model=list(config=list(family='wui_als')),output_dir=output),'forest TLS/MLS')
    expect_false(dir.exists(output))
  }
})

test_that('LO-1 merging includes reference once and preserves scan identity', {
  for(pkg in c('lidR','rlas','sf'))skip_if_not_installed(pkg)
  env<-lo1_helper();folder<-tempfile();dir.create(folder)
  a<-lidR::LAS(data.frame(X=as.double(0:255),Y=0,Z=0,Intensity=seq_len(256),
    PointSourceID=9L,ReturnNumber=1L,NumberOfReturns=1L),check=FALSE)
  a<-lidR::add_lasattribute_manual(a,seq_len(256),'source_row','Source row','int')
  paths<-c(C=file.path(folder,'C.laz'),'1'=file.path(folder,'1.laz'))
  cloudweaveR:::.cloudweaver_write_las(a,paths[['C']])
  cloudweaveR:::.cloudweaver_write_las(a,paths[['1']])
  T<-diag(4);T[1:3,4]<-c(2,3,4)
  output<-file.path(folder,'registered.laz')
  result<-env$lo1_merge_registered(paths,list(C=diag(4),'1'=T),output)
  b<-lidR::readLAS(output)
  expect_equal(result$points,512)
  expect_equal(as.integer(table(b$registration_scan)),c(256L,256L))
  expect_equal(b$PointSourceID,rep(9L,512))
  expect_equal(b$Intensity,rep(a$Intensity,2))
  expect_equal(b$source_row,rep(seq_len(256),2))
  expect_equal(b$X,c(a$X,a$X+2),tolerance=.001)
  expect_equal(b$Y,c(rep(0,256),rep(3,256)),tolerance=.001)
  expect_equal(b$Z,c(rep(0,256),rep(4,256)),tolerance=.001)
  h<-rlas::read.lasheader(output)
  expect_equal(h[['Max X']],257,tolerance=.001)
  expect_error(env$lo1_merge_registered(paths,list(C=diag(4),'1'=T),output),'already exists')
})

test_that('LO-1 example transforms reject reflections', {
  env<-lo1_helper();path<-tempfile(fileext='.json');T<-diag(4)
  T[1:2,1:2]<-matrix(c(0,1,-1,0),2);T[1:3,4]<-c(1,2,3)
  write<-function(T)jsonlite::write_json(list(scans=list(list(),list(transform=T)),
    diagnostics=list(held_out=list(overlap=.5,rmse=.01))),path,auto_unbox=TRUE)
  write(T);expect_equal(env$lo1_transform(path)$matrix,T)
  T[1:3,1]<- -T[1:3,1];write(T);expect_error(env$lo1_transform(path),'Invalid rigid')
})
