\name{evaluate_pointnext}
\alias{evaluate_pointnext}
\title{Evaluate a model on labeled blocks}
\description{Compare predictions and reference labels in the supplied dataset. Keep test sites separate from all training and validation sites.}
\usage{
evaluate_pointnext(model,dataset,ignore=NULL,batch_size=1L)
}
\arguments{
\item{model}{A loaded model returned by cloudweaver_load_model().}
\item{dataset}{A held-out dataset created with pointnext_dataset().}
\item{ignore}{Optional vector of reference class codes to exclude.}
\item{batch_size}{Number of crops processed in an inference batch.}
}
\value{A list containing per-class precision, recall, F1, IoU and support, macro averages, overall accuracy and the confusion matrix.}
\examples{
\dontrun{
m <- cloudweaver_load_model("training-run/checkpoints/best.pt")
scores <- evaluate_pointnext(m, readRDS("test-dataset.rds"))
scores$per_class
}
}
\seealso{\code{\link{pointnext_dataset}}, \code{\link{cloudweaver_train}}}
