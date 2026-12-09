# cloudweaveR <img src="inst/img/cloudweaveR-hex.png" align="right" width="130" alt="cloudweaveR logo">

<img src="inst/img/cloudweaveR-banner.png" width="100%" alt="Forest and airborne lidar processing">

cloudweaveR classifies terrestrial, mobile and airborne lidar in R using PointNeXt-S and a C++/CUDA backend. The forest model predicts seven classes, including branches and coarse woody debris. The WUI model predicts eight airborne classes from XYZ. Forest inventory uses Arbor for tree instances and measurements and attaches connected foliage.

## Install on Windows

Extract the small `cloudweaveR-0.3.8-Windows-Setup.zip` and run `cloudweaveR-Setup.exe install`. Setup reuses a compatible R torch GPU runtime or fetches missing components. A separate offline ZIP includes all components. See the [Windows guide](docs/install-windows.md) for local asset folders and mirrors. Setup verifies component checksums and tests CUDA. Open a fresh R session and activate the installed package.

```r
source(file.path(Sys.getenv("LOCALAPPDATA"), "cloudweaveR", "0.3.8", "activate.R"))
forest <- file.path(Sys.getenv("CLOUDWEAVER_HOME"), "models", "forest_tls_mls", "best.pt")
segment_lidar("plot.laz", forest, output = "plot_semantic.laz")
inventory <- cloudweaver_inventory_file("plot.laz", forest, "inventory", write_cloudcompare = TRUE)
inventory$paths
```

Prediction, inventory, viewing and pairwise registration accept LAS, LAZ, TXT, PTX, PLY and PCD in meters. Install CloudCompare for PTX, point-cloud PLY, PCD and optional BIN export. Set `CLOUDCOMPARE_EXE` if the executable is outside its standard location. TXT accepts XYZ, XYZ intensity, XYZ RGB, or XYZ intensity RGB. Named columns can also supply Classification (0–31). Non-LAS inputs retain fields supported by their converter. Prediction writes LAS/LAZ.

Forest inventory defaults to PTD and writes a single attributed cloud. Use `ground_method="csf"` to select lidR's cloth filter with the training-time parameters, `cache_prepared=TRUE` to save full prepared data, or `write_semantic=TRUE` for a separate semantic cloud. A CloudCompare BIN includes measured DBH bands and labels for accepted trees.

## Guides

- [Windows installation and command-line usage](docs/install-windows.md)
- [Train, fine-tune, resume and evaluate](docs/model-training-guide.md)
- [Released architectures and sampling](docs/architecture.md)
- [Model cards](docs/model-cards.md)
- [Forest inventory and measurement fields](docs/arbor-integration.md)
- [Build from source and run tests](docs/source-install.md)
- [Citations](docs/references.md) and [third-party notices](THIRD_PARTY.md)
