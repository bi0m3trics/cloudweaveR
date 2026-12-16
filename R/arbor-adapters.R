# cloudweaveR-owned R adapters for UNMODIFIED upstream Arbor.
# See docs/arbor-compatibility.md for the maintained API surface and tests.
.cw_arbor_api <- function() {
  if(!requireNamespace('arbor',quietly=TRUE))stop('Install Arbor from r-lidar/arbor on GitHub.')
  required<-c('segment_semantic','find_seeds','segment_instance','transfer_attributes',
              'qsf','qsf_log','qsm_dbh','qsm_treeid','qsm_volume')
  if(!all(required%in%getNamespaceExports('arbor')))stop('Unsupported Arbor public API. Install pinned Arbor 1.1.5; see docs/arbor-compatibility.md.')
  fit<-get0('fit_circloid_cpp',envir=asNamespace('arbor'),inherits=FALSE)
  if(!is.function(fit)||!identical(names(formals(fit)),c('x','from','to','tolerance','complexity')))
    stop('Arbor Orbicular API changed or is unavailable; see arbor-compatibility.md.')
  list(fit=fit,version=as.character(utils::packageVersion('arbor')))
}

.cw_arbor_native_params <- function(params) {
  # This control belongs to our DBH adapter; stock QSM does not accept it.
  params$qsm$ransac_tolerance<-NULL
  params
}

.cw_arbor_passages <- function(las,params) {
  .cw_arbor_api()
  mask<-data.table::copy(las$foliage);probability<-data.table::copy(las$pwood)
  rows<-data.table::copy(las$cw_row)
  # Stock Arbor exposes passage accumulation only through this entry point.
  # Its temporary semantic classification is discarded, never exported or used
  # for seed/instance selection. The compact cloud contains learned wood + ground.
  las<-arbor::segment_semantic(las,.cw_arbor_native_params(params))
  if(!identical(las$cw_row,rows)||!all(c('passage','UserData')%in%names(las@data)))
    stop('Arbor passage adapter contract changed: row order or required outputs.')
  las@data$foliage<-mask;las@data$pwood<-probability
  las
}

# Native Orbicular cross-section fitting at the native QSM breast-height plane.
# Stock QSM cylinders/volume are not rescaled or silently refitted.
.cw_arbor_dbh <- function(qsm,xyz,bh,tolerance,slab=.2,min_points=30L,
                          min_arc=180,min_inlier=60) {
  native<-.cw_arbor_api()
  location<-arbor::qsm_dbh(qsm,bh=bh)
  if(nrow(location)!=1L||!all(c('x','y','z','nx','ny','nz','dbh')%in%names(location)))
    stop('Arbor DBH location API changed.')
  center<-as.numeric(location[1,c('x','y','z')])
  direction<-as.numeric(location[1,c('nx','ny','nz')]);direction<-direction/sqrt(sum(direction^2))
  if(any(!is.finite(c(center,direction))))stop('Invalid breast-height plane.')
  delta<-sweep(as.matrix(xyz),2,center,'-');along<-drop(delta%*%direction)
  radial<-sqrt(pmax(0,rowSums(delta^2)-along^2))
  # Generous local bound excludes other axes of this instance without requiring
  # the allometric diameter to be correct. The fit itself uses actual trunk data.
  radius_limit<-max(.15,as.numeric(location$dbh)*1.5)
  selected<-which(abs(along)<=slab/2 & radial<=radius_limit)
  if(length(selected)<min_points)stop('Too few trunk points at breast height.')
  points<-as.matrix(xyz)[selected,,drop=FALSE]
  result<-native$fit(points,center-direction*slab/2,center+direction*slab/2,
    tolerance=tolerance,complexity=1L)
  if(!isTRUE(result$success)||!is.finite(result$radius)||result$radius<=0)stop('Orbicular DBH fitting failed.')
  # A centimeter-scale stem must not use a centimeters-wide inlier band.
  effective<-min(tolerance,result$radius*.25)
  if(effective<tolerance)result<-native$fit(points,center-direction*slab/2,center+direction*slab/2,
    tolerance=effective,complexity=1L)
  if(!isTRUE(result$success)||!is.finite(result$radius)||result$radius<=0||
     !is.finite(result$covered_arc_degree)||result$covered_arc_degree<min_arc||
     !is.finite(result$percentage_inlier)||result$percentage_inlier<min_inlier)
    stop('DBH cross-section has insufficient arc coverage or inlier support.')
  list(dbh=2*result$radius,points=length(selected),arc=result$covered_arc_degree,
    inlier=result$percentage_inlier,tolerance=effective,location=center)
}
