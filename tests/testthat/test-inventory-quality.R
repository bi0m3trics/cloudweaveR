test_that('valid measured DBH survives a flagged QSM while edge exclusion remains', {
  a<-data.frame(treeID=1:4,volume_m3=c(.1,.2,.3,.4),qsm_ok=c(FALSE,TRUE,FALSE,TRUE),
    in_aoi=TRUE,edge_tree=c(FALSE,TRUE,FALSE,FALSE),context_edge=FALSE,small_tree=FALSE,
    height_m=5,dbh_source=c('Orbicular trunk cross-section','Orbicular trunk cross-section',
      'allometry','Orbicular trunk cross-section'),dbh_m=c(.12,.08,.03,.009),crown_base_m=1)
  r<-cloudweaverR:::.cw_inventory_quality(a,2,.01)
  expect_identical(r$included,c(TRUE,FALSE,FALSE,FALSE))
  expect_true(is.na(r$volume_m3[1]))
  expect_equal(r$qsm_volume_m3[1],.1)
  expect_equal(r$dbh_m[1],.12)
  expect_equal(r$volume_status[1],'unavailable_QSM_flagged')
  expect_equal(r$volume_status[2],'native_QSM')
  expect_equal(r$exclusion_reason[2],'scan_edge')
  expect_equal(r$exclusion_reason[3:4],rep('dbh_unavailable_or_small',2))
})
