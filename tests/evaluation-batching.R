library(cloudweaverR)
library(torch)
cloudweaverR:::pointnext_native_load()
spec <- cloudweaver_model_spec("forest_tls_mls", epochs = 1L, seed = 7L)
model <- cloudweaverR:::cloudweaver_build_model(spec, "cpu")
set.seed(7)
blocks <- lapply(seq_len(4L), function(index) {
  xyz <- matrix(rnorm(256L * 3L), 256L, 3L)
  list(
    xyz = xyz,
    features = cbind(xyz, matrix(runif(256L * 4L), 256L, 4L)),
    labels = sample(0:6, 256L, replace = TRUE)
  )
})
dataset <- pointnext_dataset(
  blocks, paste0("site-", seq_along(blocks)), 256L, spec$feature_schema
)
single <- evaluate_pointnext(model, dataset, batch_size = 1L)
batched <- evaluate_pointnext(model, dataset, batch_size = 2L)
stopifnot(
  identical(single$confusion, batched$confusion),
  isTRUE(all.equal(single$accuracy, batched$accuracy)),
  isTRUE(all.equal(single$macro, batched$macro))
)
cat("Batched evaluation matches single-crop evaluation\n")
