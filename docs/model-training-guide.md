# Train and fine-tune cloudweaveR models

Use the Windows deployment for its native backend and checkpoints. Run the examples in R, or save the relevant blocks in order as an R script and run `Rscript.exe train.R` from PowerShell. The examples target the 0.3.8 forest and WUI models. See the [released architectures](architecture.md) for channel order, neighborhoods, class codes and checkpoint identities.

This guide targets the 0.3.9 source and unchanged released weights. The repository
is public; published release assets supply the checkpoints and runtime. Until
0.3.9 is published, activate the version actually installed. `epochs=100L` below
is an example; replace it with the desired total epoch horizon. Training and
loading native checkpoints use R torch, with no Python or arbitrary `.pth` import.

**IVF choice:** raw forest inference now defaults to `ivf=FALSE`. Imported legacy
training cells retain their existing preprocessing; changing a prediction flag
does not rebuild training data. Record whether new labeled blocks were prepared
with IVF and compare matching inference choices on held-out sites. The previous
weights were trained with IVF. Use `ivf=TRUE, ground_method="csf"` for the prior
raw preprocessing choices. See [preprocessing](preprocessing.md).

Seeds control R/torch sampling and saved RNG state, but CUDA kernels and parallel
reductions can be nondeterministic. Resume metadata is not a guarantee of bitwise
identity across devices, drivers or library versions. Compare held-out metrics
and record the exact runtime alongside the seed.

## Start a session

```r
install_dir <- file.path(Sys.getenv("LOCALAPPDATA"), "cloudweaveR", "0.3.9")
source(file.path(install_dir, "activate.R"))
library(cloudweaveR)
family <- "forest_tls_mls"  # or "wui_als"
checkpoint <- file.path(install_dir, "models", family, "best.pt")
device <- "cuda"
```

## Fine-tune a released checkpoint on new labeled plots

Keep the original classes and feature definitions. The transfer entry point loads all learned layers, including the classifier, and starts a fresh AdamW optimizer and schedule. The trainer takes the feature schema from the initialization checkpoint automatically. Supply a matching family and class vector. Build or verify the actual block features using the checkpoint's names, order, units and point budget. Forest manifests using meters/metres are compatible. A prepared 13-channel WUI dataset must be rebuilt as XYZ to fine-tune the released WUI model.

```r
base <- cloudweaver_load_model(checkpoint, "cpu")  # inspect metadata before allocating GPU memory
cfg <- base$config
spec <- cloudweaver_model_spec(family, epochs = 100L, seed = 43L)
stopifnot(identical(cfg$classes, unname(spec$classes)))
schema <- cfg$feature_schema
budget <- cfg$crop_point_budget
print(schema$names)
```

**Prepare labels and splits.** Use hand-labeled semantic codes, one per point. Assign whole plots or acquisition sites to train, validation and test before cropping. For ALS use source tiles with spatially separated footprints. Keep overlapping scans of one plot together. Use validation to select a checkpoint and reserve test sites for the final comparison. For branches and coarse woody debris, report the number of reference points alongside each class's IoU and recall.

The example below expects a CSV with columns `path,site,split`. Each path is an absolute path to one bounded RDS crop. Use split values `train`, `validation` and `test`. Each crop contains `xyz` (N by 3, meters), `features` (N by C in checkpoint order) and `labels` (N integer semantic codes). A logical `supervise` vector can exclude buffer or padding points from loss. Each crop requires at least 256 rows. Use equal-sized training crops for batching. The dataset budget is 16,384 for forest and 4,096 for WUI.

For example, given a prepared, bounded, labeled data frame named `points`, save one training block as follows. For migrated forest weights, precompute HAG and the three 0.10 m covariance features on the checkpoint's 0.04 m representatives. The 0.3.8 CSF option uses lidR with the original cloth parameters. Forest geometry uses X/Y/HAG, including the third model coordinate. Keep a separate uncentered HAG feature. For WUI, crop 50 m blocks and select 0.15 m voxel representatives. Supply physical XYZ in meters. The loader centers each crop and applies the saved channel scales. Applying those scales in the input a second time would change the model inputs.

```r
xyz <- if (family == "forest_tls_mls") {
  as.matrix(points[, c("X", "Y", "hag")])
} else {
  as.matrix(points[, c("X", "Y", "Z")])
}
features <- as.matrix(points[, schema$names, drop = FALSE])
features[, schema$coordinate_channels] <- xyz
stopifnot(nrow(xyz) >= 256L, all(is.finite(xyz)), all(is.finite(features)),
          all(points$label %in% cfg$classes))
saveRDS(list(xyz = xyz, features = features, labels = as.integer(points$label)),
        "D:/training/blocks/plot01-crop01.rds")
```

Build datasets and start training after preparing all three splits. The learning rate below is an example fine-tuning setting. Use a new run directory for a new experiment.

```r
index <- read.csv("D:/training/blocks.csv", stringsAsFactors = FALSE)
stopifnot(all(file.exists(index$path)), !anyDuplicated(index$path),
          setequal(unique(index$split), c("train", "validation", "test")),
          all(tapply(index$split, index$site, function(x) length(unique(x))) == 1L))
dataset <- function(split) {
  rows <- index[index$split == split, ]
  pointnext_dataset(rows$path, rows$site, point_budget = budget, feature_schema = schema)
}
prepared <- list(train = dataset("train"), validation = dataset("validation"))
test <- dataset("test")
out <- "D:/runs/forest-transfer-01"  # choose a separate directory for WUI
fit <- function(...) cloudweaver_transfer(checkpoint, spec, prepared, out,
  device = device, lr = 0.0001, batch_size = 2L, ...)
fit()
```

After interruption, run the same setup and replace `fit()` with `fit(resume = file.path(out, "checkpoints", "latest.pt"))`. Keep the initialization checkpoint, dataset splits, overrides and total epoch horizon identical. This reconstructs the transferred configuration before restoring optimizer, RNG and schedule state. Use a new transfer run to start another schedule from a selected checkpoint.

## Train a new model from random initialization

For a new seven-class forest model, the package can read an existing cloudweaveR cache directly. Supply the directory containing `spatial_cells/*_cells.json` and the referenced NPZ cells. The importer reads XYZ, HAG, labels and eigenfeatures, retains original test cells and draws validation cells from the original training partition. This built-in split measures cell-level generalization. For a plot-held-out experiment, construct the split manifest above using whole plots.

```r
spec <- cloudweaver_model_spec("forest_tls_mls", epochs = 100L, seed = 43L)
data <- cloudweaver_prepare_forest("D:/data/cloudweaver-cache", "D:/data/forest-blocks",
  point_budget = 16384L, feature_preset = "eigen7", seed = 43L)
out <- "D:/runs/forest-scratch-01"
cloudweaver_train(spec, data, out, device = device)
test <- data$datasets$test
```

For a new WUI model using the default 13 features, set `spec <- cloudweaver_model_spec("wui_als", epochs = 100L)`, assign `schema <- spec$feature_schema` and `budget <- spec$data$point_budget`, and build the three datasets with the CSV example. Supply all 13 named predictors in their declared units. Call `cloudweaver_train(spec, prepared, out, device = device)` with a fresh output directory. This produces the generic WUI feature model. The released WUI network has three XYZ channels. Similarly, the generic forest builder uses a different voxel representative rule from the migrated forest release.

**Random initialization with the exact released architecture and inference settings.** For either family, use the transfer setup and matching blocks above. The following source-level recipe creates a fresh model from the entire loaded configuration, including the released voxel or buffered-inference settings. The two triple-colon functions are internal to this implementation. Pin the package version for this recipe. The random model file carries configuration and fresh weights. Record the source template SHA and the new initialization seed with the run.

```r
torch::torch_manual_seed(43L)
cfg$migration <- NULL  # fresh weights have no cloudweaveR migration provenance
fresh <- cloudweaveR:::.model(cfg)
random_init <- "D:/runs/exact-architecture-init-01.pt"
cloudweaveR:::save_pointnext(fresh, random_init)
out <- "D:/runs/exact-architecture-scratch-01"
cloudweaver_train(spec, prepared, out, device = device, init_checkpoint = random_init)
```

On resume, reuse the saved initialization file. For generic scratch runs, resume with the original `cloudweaver_train()` call plus `resume = file.path(out, "checkpoints", "latest.pt")`. For exact-architecture scratch runs, also supply the same saved initialization file. Training a different class head requires explicit class/schema and deployment work. The public transfer helper supports an identical class vocabulary.

## Evaluate and predict

```r
best <- cloudweaver_load_model(file.path(out, "checkpoints", "best.pt"), device)
scores <- evaluate_pointnext(best, test)
print(scores$per_class)
print(scores$confusion)   # reference rows, predicted columns
print(scores$accuracy)
if (family == "forest_tls_mls") {
  source("examples/lo1-common.R") # source checkout root
  inputs <- lo1_inputs()
  segment_lidar(inputs[["C"]], best, output="results/LO-1/new-model-semantic.laz")
} else {
  message("Use a held-out ALS file for WUI inference; LO-1 is a TLS example.")
}
# The released forest voxel model supports ivf=TRUE for legacy filtering.
```

The default selection metric is validation macro IoU. Compare the base model and the fine-tuned model on the same held-out blocks. Crop metrics and full-scan metrics can differ because deployment samples and combines predictions spatially. The forest inventory workflow can subsequently assign tree IDs with Arbor. Both neural networks train on semantic targets.
