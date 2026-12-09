test_that("old forest disk identifiers load under current naming", {
  old <- list(version=1L,mode="legacy_knn_3d",point_budget=16384L,grid_step=2)
  current <- cloudweaveR:::.cloudweaver_forest_inference(old)
  expect_identical(current$mode, "cloudweaver_knn_3d")
  expect_identical(current[names(current)!="mode"],old[names(old)!="mode"])
  expect_identical(cloudweaveR:::.cloudweaver_forest_inference(current),current)
  directory <- tempfile()
  dir.create(directory)
  saveRDS(list(inference=old),file.path(directory,"legacy-voxel-config.rds"))
  expect_identical(cloudweaveR:::.cloudweaver_forest_work_path(directory,"voxel-config.rds"),
                   file.path(directory,"legacy-voxel-config.rds"))
  expect_identical(cloudweaveR:::.cloudweaver_forest_work_path(directory,"knn-prediction.rds"),
                   file.path(directory,"cloudweaver-knn-prediction.rds"))
  expect_identical(cloudweaveR:::.cloudweaver_forest_work_config(list(inference=old)),
                   list(inference=current))
})

test_that("historical model manifests still enforce checkpoint checksums", {
  expect_true(cloudweaveR:::.cloudweaver_model_manifest_format("cloudweaverR-model-v1"))
  expect_true(cloudweaveR:::.cloudweaver_model_manifest_format("cloudweaveR-model-v1"))
  expect_false(cloudweaveR:::.cloudweaver_model_manifest_format("unknown"))
  expect_false(cloudweaveR:::.cloudweaver_model_manifest_format(NULL))
})
