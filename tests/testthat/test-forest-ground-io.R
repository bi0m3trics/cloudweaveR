test_that("forest inventory writes the requested clouds and keys its cache by terrain method", {
  for (pkg in c("arbor","lidR","geometry","data.table","sf","rlas")) skip_if_not_installed(pkg)
  skip_if_not(exists("fit_circloid_cpp", asNamespace("arbor")))
  # Paired returns survive the native isolated-voxel filter.
  xy <- expand.grid(X=seq(0,20,.8), Y=seq(0,20,.8))
  xy <- rbind(xy,transform(xy,X=X+.002))
  las <- lidR::LAS(data.frame(xy,Z=.01*xy$X,Intensity=100L,Classification=1L),check=FALSE)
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
  legacy <- run(ground_method="csf",cache_prepared=TRUE,write_semantic=TRUE,write_cloudcompare=has_cc)
  expect_null(default$paths$cloudcompare)
  if (has_cc) expect_true(file.exists(legacy$paths$cloudcompare))
  for (x in list(default,legacy)) {
    cloud <- lidR::readLAS(x$paths$las)
    expect_true(all(c("pred_label","treeID") %in% names(cloud@data)))
    expect_equal(nrow(cloud@data),nrow(xy))
  }
  expect_null(default$paths$semantics)
  expect_length(list.files(dirname(default$paths$las),pattern="[.]la[sz]$"),1L)
  expect_true(file.exists(legacy$paths$semantics))
  work <- function(x) file.path(dirname(x$paths$las),"semantic-work")
  expect_false(file.exists(file.path(work(default),"full-features.rds")))
  expect_true(file.exists(file.path(work(legacy),"full-features.rds")))
  expect_identical(readRDS(file.path(work(default),"preprocessing.rds"))$ground_method,"ptd")
  expect_identical(readRDS(file.path(work(legacy),"preprocessing.rds"))$ground_method,"csf")
  expect_error(segment_lidar(input,model,output=tempfile(fileext=".las"),work_dir=work(legacy)),
               "different source, model or preprocessing stack")
})
