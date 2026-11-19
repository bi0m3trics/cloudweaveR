test_that('stock Arbor supplies the maintained fitter API and centimeter thresholds', {
  skip_if_not_installed('arbor')
  p<-cloudweaver_arbor_parameters()
  expect_equal(p$qsm$min_measurable_dbh,.01)
  expect_equal(p$qsm$min_measurable_radius,.005)
  expect_equal(p$qsm$ransac_tolerance,.01)
  native<-cloudweaverR:::.cw_arbor_native_params(p)
  expect_false('ransac_tolerance'%in%names(native$qsm))
  expect_identical(native$qsm$min_measurable_dbh,.01)
})

test_that('DBH adapter measures an observed cross-section rather than the QSM radius', {
  skip_if_not_installed('arbor')
  q<-data.frame(cyl_ID=1:30,parent_ID=0:29,startX=0,startY=0,startZ=(0:29)/10,
    endX=0,endY=0,endZ=(1:30)/10,axis_ID=1L,branch_order=0L,
    dist_to_root=(.5:29.5)/10,subtree_length=3-(0:29)/10,radius=.2)
  class(q)<-c('qsm',class(q))
  location<-arbor::qsm_dbh(q,bh=1.37)
  theta<-seq(0,2*pi,length.out=361)[-361]
  xyz<-cbind(.02*cos(theta),.02*sin(theta),location$z+rep(c(-.04,0,.04),120))
  result<-cloudweaverR:::.cw_arbor_dbh(q,xyz,1.37,.01)
  expect_equal(result$dbh,.04,tolerance=.001)
  expect_gt(result$arc,300)
  expect_gt(result$inlier,95)
  expect_lte(result$tolerance,.00501)
  expect_equal(q$radius,rep(.2,30))
  expect_error(cloudweaverR:::.cw_arbor_dbh(q,xyz[1:10,],1.37,.01),'Too few')
})

test_that('WUI is canonical while old model family metadata remains readable', {
  expect_equal(cloudweaver_model_families()$family,c('forest_tls_mls','wui_als'))
  expect_equal(cloudweaver_model_spec('wui_als')$family,'wui_als')
  expect_equal(cloudweaver_model_spec('dales_als')$family,'wui_als')
  cfg<-list(family='dales_als',feature_schema=list(preprocessing=list(family='dales_als')),
    data_contract=list(sources='DALES Objects'))
  actual<-cloudweaverR:::.cloudweaver_canonical_config(cfg)
  expect_equal(actual$family,'wui_als')
  expect_equal(actual$feature_schema$preprocessing$family,'wui_als')
  expect_identical(actual$data_contract,cfg$data_contract)
  expect_identical(cloudweaverR:::.cloudweaver_canonical_config(actual),actual)
})
