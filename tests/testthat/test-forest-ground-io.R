test_that("forest inventory writes the requested clouds and keys its cache by terrain method", {
  for (pkg in c("arbor","lidR","geometry","data.table","sf","rlas")) skip_if_not_installed(pkg)
  skip_if_not(exists("fit_circloid_cpp", asNamespace("arbor")))
  # Paired returns survive the native isolated-voxel filter.
  xy <- expand.grid(X=seq(0,20,.8), Y=seq(0,20,.8))
  xy <- rbind(xy,transform(xy,X=X+.002))
  d <- rbind(data.frame(xy,Z=.01*xy$X,Intensity=100L,Classification=1L),
    data.frame(X=10.3,Y=10.3,Z=.103,Intensity=999L,Classification=1L))
  las <- lidR::LAS(d,check=FALSE)
  input <- tempfile(fileext=".las")
  lidR::writeLAS(las,input)
  spec <- cloudweaver_model_spec("forest_tls_mls")
  config <- list(family=spec$family,classes=spec$classes,feature_schema=spec$feature_schema,
    crop_point_budget=256L,crop_contract=list(version=1L,mode="core_context",core_size=2,
      crop_radius=4,core_budget=128L,context_pool_size=256L,seed=42L),
    voxel_contract=list(version=1L,size=.04,origin="source_min_xy_hag",features="voxel",
      representative="first_source_row",ties="lowest_source_index"))
  model <- list(config=config,state_dict=function()list())
  # Exercise actual preparation, cache, file readers, inventory and file writers.
  local_mocked_bindings(.predict_forest_knn=function(model,las,...) {
    n <- nrow(las@data)
    list(label=integer(n),confidence=rep(1,n),foliage_probability=numeric(n))
  },.package="cloudweaveR")
  run <- function(...) cloudweaver_inventory_file(input,model,tempfile(),verbose=FALSE,
    output_format="las",buffer=0,edge_buffer=0,threads=1L,...)
  default <- run()
  has_cc <- !is.null(tryCatch(cloudweaveR:::.cw_cloudcompare(),error=function(e)NULL))
  legacy <- run(ground_method="csf",ivf=TRUE,cache_prepared=TRUE,write_semantic=TRUE,write_cloudcompare=has_cc)
  expect_null(default$paths$cloudcompare)
  if (has_cc) expect_true(file.exists(legacy$paths$cloudcompare))
  for (x in list(default,legacy)) {
    cloud <- lidR::readLAS(x$paths$las)
    expect_true(all(c("pred_label","treeID") %in% names(cloud@data)))
    expected <- if(identical(x$paths$las,default$paths$las))nrow(xy)+1L else nrow(xy)
    expect_equal(nrow(cloud@data),expected)
  }
  retained <- lidR::readLAS(default$paths$las)
  expect_equal(retained$Intensity,las$Intensity)
  expect_equal(retained$X,las$X)
  expect_equal(retained$Y,las$Y)
  expect_equal(retained$Z,las$Z)
  expect_true(999L %in% retained$Intensity)
  expect_false(999L %in% lidR::readLAS(legacy$paths$las)$Intensity)
  expect_null(default$paths$semantics)
  expect_length(list.files(dirname(default$paths$las),pattern="[.]la[sz]$"),1L)
  expect_true(file.exists(legacy$paths$semantics))
  work <- function(x) file.path(dirname(x$paths$las),"semantic-work")
  expect_false(file.exists(file.path(work(default),"full-features.rds")))
  expect_true(file.exists(file.path(work(legacy),"full-features.rds")))
  expect_identical(readRDS(file.path(work(default),"preprocessing.rds"))$ground_method,"ptd")
  expect_identical(readRDS(file.path(work(legacy),"preprocessing.rds"))$ground_method,"csf")
  expect_false(readRDS(file.path(work(default),"preprocessing.rds"))$ivf$enabled)
  expect_true(readRDS(file.path(work(legacy),"preprocessing.rds"))$ivf$enabled)
  expect_false(readRDS(default$paths$manifest)$ivf)
  expect_true(readRDS(legacy$paths$manifest)$ivf)
  cache <- file.path(work(default),"cloudweaver-voxel-config.rds")
  expect_false(readRDS(cache)$ivf)
  expect_error(segment_lidar(input,model,output=tempfile(fileext=".las"),work_dir=work(default),ivf=TRUE),
               "different source, model or preprocessing stack")
  expect_error(segment_lidar(input,model,output=tempfile(fileext=".las"),work_dir=work(legacy),ground_method="csf",ivf=FALSE),
               "different source, model or preprocessing stack")
  same <- segment_lidar(input,model,output=tempfile(fileext=".las"),work_dir=work(legacy),ground_method="csf",ivf=TRUE)
  expect_equal(nrow(same@data),nrow(xy))
  current <- readRDS(cache)
  older <- current;older$version<-3L;older$ivf<-NULL
  saveRDS(older,cache)
  expect_error(segment_lidar(input,model,output=tempfile(fileext=".las"),work_dir=work(default)),
               "different source, model or preprocessing stack")
  saveRDS(current,cache)
  expect_error(segment_lidar(input,model,output=tempfile(fileext=".las"),work_dir=work(legacy)),
               "different source, model or preprocessing stack")
})
