\name{cloudweaver_inventory_file}
\alias{cloudweaver_inventory_file}
\alias{cloudweaver_inventory_las}
\alias{cloudweaver_arbor_parameters}
\title{CloudWeaver Semantics and Native Arbor Forest Inventory}
\description{Run native Arbor seed detection, woody instances, Orbicular diameter
fitting and QSM reconstruction after CloudWeaver forest semantics. Preserve native
progress reporting and learned fields. Write attributed points, accepted trees,
an exclusion audit, cylinders, parameters and timings.}
\usage{
cloudweaver_arbor_parameters()
cloudweaver_inventory_las(las, arbor_params=NULL, plot_center=NULL,
 plot_radius=11.28, buffer=10, edge_buffer=buffer, dbh_height=1.37,
 min_height=2, min_dbh=.01, foliage_distance=.5, threads=8L, verbose=TRUE,
 foliage_method=c("connected", "nearest"), foliage_voxel=.1,
 foliage_gap=.2, foliage_max_path=5)
cloudweaver_inventory_file(input, model, output_dir, device="cuda",
 batch_size=8L, max_points=120000000, output_format=c("laz", "las"), ...)
}
\arguments{
\item{las}{Forest LAS with pred_label, pred_conf and hag.}
\item{arbor_params}{Complete or partial named native Arbor parameter list.}
\item{plot_center}{Optional c(x,y) circular plot center in projected meters.}
\item{plot_radius}{Circular plot radius in meters.}
\item{buffer}{Additional processing context outside the plot, in meters.}
\item{edge_buffer}{Stem exclusion distance inside the input convex hull.}
\item{dbh_height}{Native QSM distance along the stem from its ground root, meters.}
\item{min_height,min_dbh}{Minimum accepted tree height and diameter, meters.}
\item{foliage_distance}{Maximum direct foliage-to-assigned-wood anchor distance, meters.}
\item{foliage_method}{Connected foliage extension, or legacy nearest-wood only.}
\item{foliage_voxel}{Foliage graph voxel width in meters.}
\item{foliage_gap}{Maximum distance between neighboring foliage representatives, from 1 to 4 voxel widths.}
\item{foliage_max_path}{Maximum accumulated foliage-to-wood path distance, meters.}
\item{threads}{Native worker count.}
\item{verbose}{Emit workflow messages; native Arbor progress remains enabled.}
\item{input}{One raw TLS/MLS LAS or LAZ.}
\item{model}{Forest model or native checkpoint path.}
\item{output_dir}{New or empty output directory.}
\item{device}{Torch device, e.g. cuda or cpu.}
\item{batch_size,max_points}{Prediction batch size and input point-count guard.}
\item{output_format}{Attributed point-cloud format.}
\item{...}{Named controls for cloudweaver_inventory_las.}
}
\details{Uses unmodified Arbor with maintained CloudWeaver R adapters.
Native parameters are exposed. The added qsm$ransac_tolerance controls only
the native Orbicular DBH cross-section adapter, not the built-in QSM fitting.
Defaults permit 1 cm measurable DBH and 0.5 cm radius.
Trunk and branch classes enter Pathfinder; foliage extends fixed woody IDs
through bounded connectivity. The returned treeID is wood plus foliage.

Public extra fields are pred_label, pred_conf, hag, foliage_prob and treeID.
foliage_prob is CloudWeaver's class-4 semantic probability, not Arbor's likelihood
or instance confidence. pred_conf is the winning-class probability. Other
diagnostics, including foliage_link_m, are stored in sidecars by the file workflow.
Standard LAS fields remain; other extra attributes are omitted from public files.

DBH is fitted to trunk points at the native 1.37 m breast-height plane. Height
uses the highest assigned point; crown base uses the lowest attached foliage
relative to root Z. QSM warnings invalidate volume, not an independently measured
DBH. The audit retains native estimates and reasons. Circular/scan-edge exclusions
affect the accepted tree list, not the returned instances.
}
\value{Parameter list, or list containing las, accepted trees, all-tree audit,
qsf, seeds, qsf_log and settings. The file workflow also returns paths and timings.}
\seealso{\code{cloudweaver_predict_file}, \code{cloudweaver_arbor_instances}}
