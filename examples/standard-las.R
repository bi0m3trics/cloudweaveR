library(cloudweaverR)
library(lidR)

# Install a matching R torch/LibTorch runtime and native backend first.
# The final model is supplied separately after training completes.
model <- cloudweaver_load_model("model/best.pt", device="cuda")
las <- readLAS("site.laz")
segmented <- cloudweaver_segment(las, model, work_dir="site-work",
                              spatial_votes=3, threads=8)
writeLAS(segmented, "site_segmented.laz")

# Restart inference with identical model/input/settings and the same work_dir.
# The original las remains unchanged. Output class codes follow model$config$classes.
