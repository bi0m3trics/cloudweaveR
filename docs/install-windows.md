# Windows installation and command-line usage

Use Windows x64, 64-bit R 4.6.x, a compatible NVIDIA driver and the Microsoft Visual C++ x64 runtime. Install CloudCompare for PTX, PLY, PCD or measurement BINs. Extract the small `cloudweaveR-0.3.8-Windows-Setup.zip` to a writable directory. Setup checks the existing R torch runtime in `TORCH_HOME`, installed R libraries and cloudweaveR caches. It reuses a runtime in place after a matching LibTorch build and live CUDA tests pass. Keep that runtime at its original path. If needed, setup obtains missing runtime components and verifies their SHA-256 checksums.

Setup looks for each missing archive in a sibling `assets` folder, then in the local directory or HTTPS mirror specified by `CLOUDWEAVER_ASSET_SOURCE`. With no override it uses the tagged GitHub release. For example, set `$env:CLOUDWEAVER_ASSET_SOURCE = "D:/cloudweaveR/assets"` in PowerShell before setup. An explicit source must contain every missing archive. For disconnected installation, extract the optional offline ZIP with its complete assets folder.

The native DLL includes Ampere targets 8.0 and 8.6, Ada 8.9, and Blackwell 10.0, 10.3 and 12.0. Setup tests the selected CUDA device with point operations and convolution backpropagation. A compatible NVIDIA driver is required.

 In PowerShell, change to the extracted directory and run:

```powershell
.\cloudweaveR-Setup.exe install
```

Setup verifies the files, installs the package and models, and exercises GPU forward and backward operations. Its final message identifies the activation script. To classify a forest or airborne scan from the extracted directory:

```powershell
Rscript.exe .\segment-files.R --mls="D:/lidar/forest.laz" --output="D:/results/forest"
Rscript.exe .\segment-files.R --als="D:/lidar/airborne.las" --output="D:/results/airborne"
```

In a fresh R session:

```r
source(file.path(Sys.getenv("LOCALAPPDATA"),"cloudweaveR","0.3.8","activate.R"))
root <- Sys.getenv("CLOUDWEAVER_HOME")
fit <- cloudweaver_inventory_file("D:/lidar/forest.laz",file.path(root,"models","forest_tls_mls","best.pt"),
                                  "D:/results/inventory",write_cloudcompare=TRUE)
print(fit$paths)
```

For a custom installation set `CLOUDWEAVER_INSTALL_ROOT` before setup and use the activation path printed by the installer. The training and architecture guides accompany the setup and are installed under the package's guides directory (`system.file("guides",package="cloudweaveR")`).
