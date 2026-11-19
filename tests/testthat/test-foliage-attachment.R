test_that('connected crowns fill beyond the direct cutoff without joining isolated foliage', {
  attach<-getFromNamespace('.cw_connect_foliage','cloudweaverR')
  xyz<-cbind(X=c(seq(.05,1.05,.1),3.05),Y=.05,Z=2.05)
  ids<-c(7L,rep(0L,nrow(xyz)-1L));distance<-c(.4,rep(NA_real_,nrow(xyz)-1L))
  result<-attach(xyz,ids,distance,.1,.21,2)
  expect_equal(result$ids,c(rep(7L,11),0L))
  expect_equal(result$distance[11],1.4,tolerance=1e-10)
  expect_true(is.na(result$distance[12]))
  bounded<-attach(xyz,ids,distance,.1,.21,.9)
  expect_equal(bounded$ids[10],0L)
  expect_equal(ids,c(7L,rep(0L,11)))
})

test_that('competing tree anchors and existing point IDs cannot be overwritten', {
  attach<-getFromNamespace('.cw_connect_foliage','cloudweaverR')
  xyz<-cbind(X=c(seq(.05,1.05,.1),.06),Y=.05,Z=2.05)
  ids<-c(8L,rep(0L,9),12L,19L);distance<-ifelse(ids>0L,.1,NA_real_)
  result<-attach(xyz,ids,distance,.1,.21,3)
  expect_identical(result$ids[ids>0L],ids[ids>0L])
  expect_equal(result$ids[2:4],rep(8L,3))
  expect_equal(result$ids[8:10],rep(12L,3))
  expect_true(all(result$ids>0L))
  expect_identical(result$distance[ids>0L],distance[ids>0L])
  none<-attach(xyz,integer(12),rep(NA_real_,12),.1,.21,3)
  expect_identical(none$ids,integer(12))
  separated<-attach(xyz[c(1,11),],c(8L,0L),c(.1,NA_real_),.1,.21,3)
  expect_equal(separated$ids,c(8L,0L))
})

test_that('invalid graph settings are rejected', {
  attach<-getFromNamespace('.cw_connect_foliage','cloudweaverR')
  xyz<-cbind(X=c(.05,.15),Y=.05,Z=2.05)
  expect_error(attach(xyz,c(1L,0L),c(.1,NA_real_),.1,1,5),'gap/voxel')
})

test_that('LAS export omits provenance fields while preserving confidence and caller data', {
  skip_if_not_installed('lidR')
  las<-lidR::LAS(data.frame(X=c(1,2,3),Y=c(2,3,4),Z=c(10,20,30),Intensity=1:3),check=FALSE)
  fields<-list(pred_label=c(2L,4L,4L),pred_conf=c(.9,.8,.7),
    pred_direct=c(1L,0L,0L),pred_rep_id=c(1,1,1),treeID=c(9L,9L,9L),
    foliage_link_m=c(-1,.3,1.5),original_user_field=c(33,44,55))
  for(name in names(fields))las<-lidR::add_lasattribute_manual(las,fields[[name]],name,name,'double')
  before<-data.table::copy(las@data);header<-serialize(las@header,NULL)
  writer<-getFromNamespace('.cloudweaver_write_las','cloudweaverR')
  for(extension in c('.las','.laz')) {
    path<-tempfile(fileext=extension);on.exit(unlink(path),add=TRUE)
    writer(las,path,public=TRUE)
    actual<-lidR::readLAS(path)
    expect_false(any(c('pred_direct','pred_rep_id','foliage_link_m','original_user_field')%in%names(actual@data)))
    for(name in setdiff(names(before),c('pred_direct','pred_rep_id','foliage_link_m','original_user_field')))
      expect_equal(actual@data[[name]],before[[name]])
    expect_identical(las@data,before)
    expect_identical(serialize(las@header,NULL),header)
  }
})
