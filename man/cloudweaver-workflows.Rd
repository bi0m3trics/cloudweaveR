\name{cloudweaver_train}
\alias{cloudweaver_train}
\alias{cloudweaver_transfer}
\alias{cloudweaver_predict}
\title{Train, Transfer, and Predict with Registered Models}
\description{High-level workflows for native R torch PointNeXt-S model
specifications and one or more LAS/LAZ inputs.}
\usage{
cloudweaver_train(spec, prepared, output_dir, device="cuda",
 init_checkpoint=NULL, resume=NULL, ...)
cloudweaver_transfer(checkpoint, spec, prepared, output_dir,
 device="cuda", ...)
cloudweaver_predict(input, model, output_dir, device="cuda",
 suffix="_cloudweaver", ...)
}
\arguments{
\item{spec}{A registered model specification.}
\item{prepared}{Train and validation \code{pointnext_dataset} objects.}
\item{output_dir}{Run or prediction output directory.}
\item{device}{Torch device.}
\item{init_checkpoint,checkpoint}{Compatible native checkpoint used for
initialization.}
\item{resume}{Exact-run checkpoint including optimizer/scheduler state.}
\item{input}{One or more LAS/LAZ paths.}
\item{model}{Loaded model or checkpoint path.}
\item{suffix}{Output filename suffix.}
\item{...}{Validated lower-level training or prediction arguments.}
}
\value{Training functions return the native training result invisibly.
Prediction returns one summary row per completed input.}
