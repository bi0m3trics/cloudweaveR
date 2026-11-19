\name{pointnext_gpu_check}
\alias{pointnext_gpu_check}
\title{Verify the selected CUDA device and backend}
\usage{pointnext_gpu_check(device = "cuda")}
\arguments{\item{device}{CUDA device string, optionally with an index, such as \code{"cuda:1"}.}}
\description{After \code{pointnext_native_load()}, checks the selected device, recorded binary coverage, custom-kernel forward/backward and stream behavior, point operations, and LibTorch convolution backward. This executes on the requested GPU; merely listing an architecture in the binary is not hardware validation.}
\value{A list with compute capability, CUDA runtime and driver API versions, kernel coverage, proof results and build manifest. An incompatible stack raises an actionable R error. Runtime versions are CUDA integer version codes.}
