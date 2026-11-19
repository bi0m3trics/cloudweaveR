\name{pointnext_write_segmented_las}
\alias{pointnext_write_segmented_las}
\title{Write Streamed Semantic Labels into a DALES LAS or LAZ}
\description{Append a pred_label unsigned-byte extra dimension while preserving original coordinates and point attributes.}
\usage{
pointnext_write_segmented_las(path, predictions, output, classes=1:8,
 read_points=32768L)
}
\arguments{
\item{path}{Original uncompressed DALES LAS 1.2 format-0 file.}
\item{predictions}{Complete predictions.csv from streamed inference, in original record order.}
\item{output}{New LAS or LAZ path; existing outputs are never overwritten.}
\item{classes}{Allowed integer semantic class codes in 0..255.}
\item{read_points}{Bounded audit/CSV chunk size, up to one million records.}
}
\details{Point IDs must be exactly sequential and all records must have positive coverage. The native writer extends the existing Extra Bytes VLR and copies every original point byte. Source files with unsupported layouts are rejected. LAZ compression and decompression use rlas. Before committing the output, every point is checked for identical coordinates, original attributes and predicted label. Temporary disk space is proportional to cloud size; host buffers are bounded. Original Classification and SemClass remain unchanged. The output sidecar records hashes and audit provenance.}
\value{Invisibly, output path, hashes, count, class mapping and audit provenance.}
