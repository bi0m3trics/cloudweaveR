\name{dales}
\alias{pointnext_dales_classes}
\alias{pointnext_geometry}
\alias{pointnext_convert_dales}
\alias{pointnext_dales_features}
\alias{pointnext_dales_schema}
\alias{pointnext_dales_s}
\alias{pointnext_prepare_dales}
\title{DALES Conversion, Terrain and Geometry Features}
\description{Preserve DALES semantic and instance labels while estimating ground, height above ground, anisotropy and normals with native R/C++ tools.}
\usage{
pointnext_dales_classes()
pointnext_geometry(xyz, k=20L, threads=8L)
pointnext_convert_dales(input_root, output_dir, scale=1e-5,
 splits=c("train","test"))
pointnext_dales_features(converted_dir, output_dir,
 ground_method=c("csf","ptd"), ground_args=list(), k=20L, threads=8L,
 hag_k=8L, hag_rmax=200, hag_method=c("raster_tin","knnidw"),
 terrain_resolution=.5, ground_grid=1, output_format=c("laz","las"),
 max_tile_points=2e7, tiles=NULL,
 feature_schema=cloudweaver_dales_schema("eigen13"))
pointnext_dales_schema(k=20L, include_intensity=FALSE, intensity_scale=65535)
pointnext_dales_s(radius=3, device="cuda", neighbors=32L,
 feature_schema=pointnext_dales_schema(), radius_schedule=c("fixed","hierarchical"),
 crop_contract=NULL)
pointnext_prepare_dales(feature_dir, output_dir, point_budget=4096L,
 crop_radius=8, crops_per_tile=64L, validation_fraction=.2, seed=2026L,
 center_sampling=c("class_balanced","uniform"))
}
\arguments{
\item{xyz}{Numeric Nx3 original XYZ coordinates.}
\item{k,threads}{k-nearest-neighbor count and native worker threads.}
\item{include_intensity,intensity_scale}{Append original RawIntensity as a ninth input, divided by intensity_scale without clipping. The DALES default scale is 65535. Missing values are errors; the saved schema is shared by training and prediction.}
\item{input_root,converted_dir,feature_dir,output_dir}{Original DALES root with train/test directories, converted LAS folder, feature folder and new output folder.}
\item{scale}{LAS coordinate scale in meters. Labels and original intensity remain exact.}
\item{splits}{Original input split folder names.}
\item{ground_method,ground_args}{Estimated ground algorithm and named lidR CSF/PTD overrides. Original SemClass is never used to estimate ground.}
\item{hag_method,hag_k,hag_rmax}{Fast terrain-raster HAG or direct inverse-distance HAG and its k/radius controls. Both use lidR height_above_ground.}
\item{terrain_resolution,ground_grid}{Terrain raster resolution and lowest-ground-point grid spacing in meters.}
\item{output_format,max_tile_points,tiles}{LAS/LAZ output format, per-tile memory guard, and optional tile subset.}
\item{radius,device,neighbors}{Fixed physical model radius in meters, R torch device and ball-query neighbor cap.}
\item{radius_schedule,crop_contract}{Fixed radii or four doubling stage radii ending at radius; optional saved core/context prediction contract.}
\item{feature_schema}{Saved feature names, scales, centered coordinate channels, geometry recipe, explicit intensity translation, and preprocessing provenance.}
\item{point_budget,crop_radius,crops_per_tile}{Points per sampled training crop, XY cylinder radius and number of crops per original tile. Small crops may repeat points to the budget.}
\item{center_sampling}{Balance training crop centers across available semantic classes, or sample uniformly. Validation/test centers remain uniform.}
\item{validation_fraction,seed}{Fraction of official training tiles reserved for validation and reproducible split/crop seed. Official test tiles remain held out.}
}
\details{The default eigen13 builder writes XYZ, HAG, linearity, planarity,
sphericity, anisotropy, verticality, normal XYZ, and explicitly normalized
intensity. Density-balanced physical cubes supply one covariance/eigensystem
for the related geometry channels. Normals have deterministic upward
orientation; nonunique normals and derived verticality are zero with validity
flags. The legacy k-nearest-neighbor schema remains available for controlled
comparisons. Processing is one original tile at a time, with explicit size
limits. No CRS or intensity encoding is inferred. See docs/dales.md in the
source for the full provenance, precision and split contracts.}
\value{Class mapping table, geometry matrix, conversion/feature manifest, feature schema, R torch module or prepared dataset bundle.}
\examples{
pointnext_dales_classes()
grid <- as.matrix(expand.grid(x=0:4,y=0:4));xyz<-cbind(grid,0)
g <- pointnext_geometry(xyz,k=10,threads=1)
range(g[,"Anisotropy"])
}
