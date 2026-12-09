library(cloudweaverR)
library(lidR)

# Install a matching R torch/LibTorch runtime and native backend first.
# The final model is supplied separately after training completes.
model <- cloudweaver_load_model(file.path(Sys.getenv("CLOUDWEAVER_HOME"),"models","forest_tls_mls","best.pt"), device="cuda")
las <- readLAS("plot.laz")
segmented <- cloudweaver_segment(
  las, model,
  work_dir = "site-work",
  spatial_votes = 3,
  threads = 8,
  max_points = 30000000,
  output = "site_segmented.laz"
)
segmented <- spanner::colorize_las(segmented, method = "attr", attribute_name = "pred_label", palette = random.colors(10))
segmented <- spanner::colorize_las(segmented, method = "attr", attribute_name = "foliage_prob", palette = height.colors(100))
lidRviewer::view(segmented)
