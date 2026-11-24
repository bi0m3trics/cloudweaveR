> Provenance: this document describes the predecessor pointnextR core and its recorded runs. cloudweaverR reuses that implementation; see package-validation.md for tests of the independent package and LAS interface.

## TL;DR installation

Download and extract the small Windows Setup ZIP for this release. Run
`Cloudweaver-Setup.exe install` with 64-bit Windows R 4.6.x, a compatible
NVIDIA driver and the Microsoft Visual C++ x64 runtime. For the private
repository, authenticate GitHub CLI with repository read access. For offline
installation, place the component assets in an `assets` folder beside the EXE,
or set `CLOUDWEAVER_ASSET_SOURCE` to a local folder or an HTTPS mirror.

Setup compares SHA-256 hashes before downloading. The R package installs its
matched Torch, Lantern and GPU libraries into a shared per-user cache. Setup
also reuses verified R dependencies, the package and each model independently.
A default 0.3.3 installation is checked automatically. For a nonstandard
previous runtime, set `TORCH_HOME` to its location. Setup validates CUDA
forward and backward operations and both model families before writing
`activate.R`. In a fresh R session run:

```r
source(file.path(Sys.getenv("LOCALAPPDATA"), "cloudweaverR", "0.3.4", "activate.R"))
```

# Windows build and validation
Observed 2026-10-18: Windows x64 build 26300, RTX 5080 sm_120 16GB, NVIDIA driver 616.92, R 4.6.0 UCRT, torch 0.17.0, LibTorch 2.8.0+cu128/Lantern 0.17.0+cu128, Rtools45 GCC 14.3.0, MSVC 19.44.35228, CMake 3.31.6 (Visual Studio bundled), NVCC 13.3.73.
R torch auto-detection rejects CUDA 13.3. Set CUDA=12.8 explicitly to select its official supported runtime. The toolkit is NOT the runtime. Blackwell operation has been tested by actually allocating tensors and executing kernels; do not infer support from nvcc alone.

No Python is involved. The R-facing DLL uses Rtools and torch's installed torch.h/R_GetCCallable conversion and ownership helpers. The native DLL uses MSVC /MD Release, matching LibTorch C++ ABI, and NVCC for isolated raw kernels. This follows https://github.com/mlverse/lltm . No std::string, vector or Tensor object passes by value across MinGW/MSVC: only opaque Lantern handles, ints/doubles, and a borrowed error char pointer. Torch types are unwrapped with official lantern/types.h solely on MSVC side.

Version 0.1.4 supersedes the single-GPU build instructions below: use tools/build-windows.R for the broad default profile (75-real;80-real;86-real;89-real;90-real;100-real;103-real;120-real;75-virtual). It statically links the extension's CUDA runtime and inspects the actual cubins/PTX before packaging. Target computers do not need toolkit DLLs or compilers for binary installation. See transfer.md for current installation, driver requirements and compiled-versus-tested coverage. Run pointnext_gpu_check() on each intended device. The following paragraphs record the earlier single-GPU build.

Point TORCH_ROOT at torch::torch_install_path(), containing include/ and lib/, and R_TORCH_INCLUDE at system.file('include',package='torch'). No separately downloaded LibTorch may be substituted. Configure native/CMakeLists.txt with -A x64 -DCMAKE_CUDA_ARCHITECTURES=120 (choose actual device architectures). CPU native build: -DPN_CUDA=OFF. MSVC /Zc:preprocessor is required by CUDA 13.3 CCCL. CUDA sources intentionally do not include LibTorch's C++ headers; host adapter does. Runtime DLL dependencies must come from installed R torch/lib and toolkit bin. Load torch first; supply absolute native DLL path. LoadLibraryExW uses native DLL directory for dependent lookup. Do not copy arbitrary DLLs into system directories.

The local CUDA 13.3-compiled kernel/LibTorch cu128 combination passed the simple forward/backward proof. This is empirical evidence for this environment, not a blanket compatibility guarantee. Re-run proof and full tests for every compiler/runtime/GPU change. Other architectures and operating systems are unverified. No system-wide environment settings are modified.

## Troubleshooting tested failures
- R did not include the existing user library in .libPaths(): explicitly include it and pass R_LIBS to child R processes used by torch's verification.
- Automatic CUDA detection rejected toolkit13.3: select a supported official runtime explicitly with CUDA=12.8; do not rename toolkit folders or substitute arbitrary DLLs.
- cuDNN could not locate cudnn_graph64_9.dll despite basic CUDA tensors working: load through pointnext_native_load(), which adds the installed runtime lib directory to this process PATH. Test a real convolution.
- CUDA13.3 CCCL rejected traditional MSVC preprocessing: /Zc:preprocessor is set in native/CMakeLists.txt.
- Rtools make cannot create MSYS named objects under a restricted process sandbox: use a normal authorized Rtools build environment; no system-wide security settings need changing.
- Missing/locked checkpoints and native DLLs: close R sessions using a binary before rebuilding; native backend modules remain loaded for autograd lifetime safety.

Local user-library packages include lidR4.3.3, rlas1.9.5, Rcpp1.1.2 and testthat3.3.2. torch0.17.0 binary was built under R4.6.1; installed R is4.6.0 and reports a version warning. This combination passed the recorded tests but upgrading to a matching R patch version and revalidating is advisable before deployment.
