\name{cloudweaver_install_runtime}
\details{The package loads torch lazily, so this helper is callable before torch or LibTorch loads. Ordinary library(cloudweaveR) does not download runtime software. The matched release selects CUDA 12.8 and disables implicit installation. A matching published release tag or explicit local/mirror asset source is required. For manual official R torch installation, set CUDA to 12.8 before calling torch::install_torch(), then restart R. TORCH_HOME identifies the LibTorch/Lantern root, not a CUDA toolkit.}
\alias{cloudweaver_install_runtime}
\title{Install the tested Windows GPU runtime}
\usage{cloudweaver_install_runtime(source = Sys.getenv("CLOUDWEAVER_ASSET_SOURCE"))}
\arguments{\item{source}{A directory of release assets or an HTTPS mirror. The default retrieves missing assets from the tagged GitHub release.}}
\description{Tests existing R torch runtimes against the native CUDA backend. Reuses a compatible installation in place or installs verified release components in a shared per-user directory. Sets TORCH_HOME for the current process. In a fresh R session, source the package's windows/runtime.R before loading torch if Lantern has not been initialized.}
\value{The verified runtime directory, invisibly.}
