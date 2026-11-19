\name{cloudweaver_benchmark_checkpoint}
\alias{cloudweaver_benchmark_checkpoint}
\title{Benchmark Native PointNeXt Checkpoints}
\description{Measure checkpoint loading, inference throughput, sampled host
memory, CUDA allocator peak, model size, and semantic metrics on fixed crops.}
\usage{
cloudweaver_benchmark_checkpoint(checkpoint, dataset, native_dll=NULL,
 device="cuda", blocks=min(64L, length(dataset$blocks)), warmup=3L)
}
\arguments{
\item{checkpoint}{Native cloudweaverR checkpoint.}
\item{dataset}{Exactly schema-compatible pointnext dataset.}
\item{native_dll}{Native point-operation DLL.}
\item{device}{Torch device.}
\item{blocks}{Timed fixed-size blocks.}
\item{warmup}{Untimed warm-up blocks.}
}
\details{Run each checkpoint in a fresh R process for attributable CUDA peak
memory. Use identical point IDs and crop budgets when comparing models. Report
preprocessing separately from network inference.}
\value{A list containing a one-row benchmark summary and classification
metrics.}
