test_that('public exports keep only requested extra fields with stock rlas', {
  skip_if_not_installed('lidR');skip_if_not_installed('rlas')
  las<-lidR::LAS(data.frame(X=c(0,1,2),Y=c(2,3,4),Z=c(1,2,3),Intensity=1:3),check=FALSE)
  for(i in seq_len(12L))las<-lidR::add_lasattribute_manual(las,c(i,i+1,i+2),paste0('internal_',i),'Internal','float')
  values<-list(pred_label=c(2L,4L,0L),pred_confidence=c(.9,.8,.7),hag=c(1,2,0),
    foliage_prob=c(.1,.9,.01),treeID=c(1L,1L,0L),foliage_link_m=c(-1,.3,-1),
    tree_included=c(1L,1L,0L),arbor_status=c(0L,0L,1L))
  for(name in names(values))las<-lidR::add_lasattribute_manual(las,values[[name]],name,name,'double')
  before<-serialize(las,NULL)
  for(extension in c('.las','.laz')) {
    path<-tempfile(fileext=extension);on.exit(unlink(path),add=TRUE)
    cloudweaverR:::.cloudweaver_write_las(las,path,public=TRUE)
    restored<-lidR::readLAS(path)
    extras<-names(restored@header@VLR$Extra_Bytes$`Extra Bytes Description`)
    expect_setequal(extras,c('pred_label','pred_conf','hag','foliage_prob','treeID'))
    expect_equal(restored$pred_conf,values$pred_confidence,tolerance=1e-6)
    for(name in c('pred_label','hag','foliage_prob','treeID'))expect_equal(restored@data[[name]],values[[name]])
    for(name in c('X','Y','Z','Intensity'))expect_equal(restored@data[[name]],las@data[[name]])
    expect_identical(serialize(las,NULL),before)
  }
  diagnostics<-tempfile(fileext='.rds');on.exit(unlink(diagnostics),add=TRUE)
  cloudweaverR:::.cloudweaver_save_point_diagnostics(las,diagnostics)
  d<-readRDS(diagnostics)
  expect_equal(d$points,3L)
  expect_equal(d$fields$foliage_link_m,values$foliage_link_m)
  expect_identical(serialize(las,NULL),before)
})
