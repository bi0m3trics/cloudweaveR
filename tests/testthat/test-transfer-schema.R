test_that("transfer uses checkpoint channels and rejects incompatible prepared blocks", {
  spec <- cloudweaver_model_spec("wui_als",epochs=1L)
  schema <- list(names=c("X","Y","Z"),units=rep("local metres",3))
  model <- list(config=list(family=spec$family,classes=unname(spec$classes),feature_schema=schema))
  ds <- function(site) pointnext_dataset(list(list()),site,4096L,schema)
  data <- list(train=ds("train"),validation=ds("validation"))
  local_mocked_bindings(load_pointnext=function(...)model,
    train_pointnext=function(model,training,validation,...) {
      expect_identical(model$config$feature_schema,schema)
      expect_identical(training$feature_schema,schema)
      list(epoch=1L,best=1)
    },.package="cloudweaveR")
  out <- tempfile()
  cloudweaver_transfer("example.pt",spec,data,out,device="cpu")
  expect_identical(readRDS(file.path(out,"run-contract.rds"))$spec$feature_schema,schema)
  data$validation$feature_schema <- spec$feature_schema
  expect_error(cloudweaver_transfer("example.pt",spec,data,tempfile()),"validation dataset feature schema")
})
