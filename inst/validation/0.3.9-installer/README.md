# 0.3.9 installer validation — 2026-12-16

The final candidate is under
`artifacts/releases/0.3.9/final/` in the maintainer checkout. The earlier candidate
outside `final` was superseded after removing the precompiled DLL from the source
tarball. All checks below refer to the final candidate unless stated otherwise.

## Measured environment

- Windows 11 x64, build 26300; R 4.6.0; Rtools45 GCC 14.3.0 for the fresh package
  binary; Microsoft .NET Framework C# compiler for the Setup executable.
- NVIDIA RTX 5080, compute capability 12.0, driver 621.47.
- R torch 0.17.0, LibTorch 2.8.0+cu128. No CUDA 13.3 runtime was selected.
- Stock Arbor 1.1.5 and rlas 1.9.5 in the dependency components.
- The existing verified MSVC/CUDA point-operation DLL and runtime/dependency
  components were reused; the native CUDA DLL was not recompiled in this task.
  A new R package source/binary and Setup executable were built.

## Passed checks

1. The focused source regression suite, startup without a runtime and with CUDA
   13.3, no implicit downloads, documentation links/Rd/R syntax/version metadata,
   and base-R installer activation/checksum contracts.
2. The exact final source archive passed
   `R CMD check --no-manual --no-tests --no-vignettes`: **0 errors, 0 warnings,
   1 NOTE** (data.table evaluation symbols and torch module `self`). Tests were
   run separately; they were not run in this check command. Source excludes the
   precompiled DLL; the Windows binary includes it.
3. The small final Setup ZIP was extracted into a new folder and installed into
   an empty destination containing spaces. Runtime/library/model/native override
   variables were cleared, the R user library was empty, and CUDA was deliberately
   inherited as 13.3 with `TORCH_INSTALL=1`. A local asset source supplied every
   missing dependency, package, runtime and both checkpoint components. Logs
   confirm runtime archives were fetched, not reused from the development stack.
4. Installer-native CUDA forward, autograd, nondefault stream, point-operation
   and convolution-backward checks passed. Both forest and WUI checkpoints loaded
   and produced finite CUDA forward outputs.
5. A fresh R process without development paths sourced generated stable
   activation, verified checkpoint hashes and installation receipt, and passed
   CUDA forward/save-load prediction equivalence for **both** models.
6. Setup `repair` reverified the installation and reused its compatible runtime
   in place, passing GPU and both checkpoint checks again.

The installation is isolated on the build host, not a pristine Windows VM.
No Python process is used by Setup or these installed R workflows. Python is
used by the maintainer archive packer. Existing locale and R-version warnings
occurred in the maintainer environment; source tests also retain known invalid
return-metadata warnings from a CloudCompare fixture.

## Artifact identity

| Artifact | SHA-256 |
|---|---|
| Setup ZIP | `c985a456197c7445a27435db74b7102060b8180bf149294b00b257262a0ec666` |
| Source tarball | `1d8369bc03d5449404c2ef5fc17ec4cf5da3b128cc3d9d7ec685fcdc9e24fb6a` |
| Windows R binary | `8b751b8f843dc3e57aeddb8f3d07b5091df29ec01600799a23078ccb9f4e3fad` |
| Native backend DLL | `161f3dd38ecee70954e40841cc2f762da7078de1efb942e12eada47296c78a74` |
| Forest weights | `2eb4832527ec933aff8eadc4a48bab212f6e41641edfbb913bf36382f053f19e` |
| WUI weights | `9b5a633b8c533e414ea6007b488817c5937f4253423b804b79c26b7a75b3be8c` |

The Setup ZIP is 981,022 bytes; source tarball 3,278,973 bytes; R Windows binary
4,741,172 bytes. Runtime/dependency/model archives are separate release assets.
`windows/SHA256SUMS.txt` inventories all built component files.
`windows/PROVENANCE.json` records the base commit and `git_dirty: true`; the base
commit alone does not contain these uncommitted changes. Prefer a rebuild from
the reviewed commit before publishing for clean provenance.

## Still unverified

- Pristine Windows VM installation, code signing, anonymous release downloads
  after publication, and optional offline ZIP creation/installation.
- Missing-driver/missing-VC++ negative preflight tests on genuinely unconfigured
  systems. Those prerequisite checks are implemented; this host has them.
- Ampere, Ada and other Blackwell devices. Compiled targets and PTX are not
  hardware validation. Each installed device must pass the live GPU checks.
- New training, semantic F1/IoU under default-off IVF, new data/sensor accuracy,
  full-model CPU/CUDA strict numerical parity, or new performance benchmarks.

Nothing was committed, pushed, tagged or published. See the release folder's
`PUBLISHING.md` and repository `docs/releasing.md` for the maintainer handoff.
