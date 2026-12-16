# cloudweaveR semantics -> Arbor seeds/instances/QSM -> inventory and audit.
.datatable.aware <- TRUE

#' Parameters for the native Arbor inventory workflow
#' @return Arbor's complete parameter list, including qsm$ransac_tolerance in meters.
#' @export
cloudweaver_arbor_parameters <- function() {
  .cw_arbor_api()
  p <- arbor::arbor_parameters_default
  p$qsm$min_measurable_dbh <- .01
  p$qsm$min_measurable_radius <- .005
  p$qsm$ransac_tolerance <- .01 # cloudweaveR DBH adapter only, not native QSM.
  p
}

.cw_inventory_params <- function(params) {
  defaults <- cloudweaver_arbor_parameters()
  if (is.null(params)) return(defaults)
  if (!is.list(params) || is.null(names(params))) stop('arbor_params must be a named list.')
  for (section in names(params)) {
    if (!section %in% names(defaults) || !is.list(params[[section]])) stop('Unknown Arbor parameter section: ',section)
    if (length(params[[section]]) && (is.null(names(params[[section]])) || any(!nzchar(names(params[[section]]))) || anyDuplicated(names(params[[section]])))) stop('Arbor section parameters must have unique names: ',section)
    unknown <- setdiff(names(params[[section]]),names(defaults[[section]]))
    if (length(unknown)) stop('Unknown Arbor parameter: ',section,'$',paste(unknown,collapse=', '))
  }
  p <- utils::modifyList(defaults, params)
  for (section in names(defaults)) for (key in names(defaults[[section]])) {
    x <- p[[section]][[key]]; template <- defaults[[section]][[key]]
    variable_length <- section=='seed' && key=='slice_at'
    if ((!variable_length && length(x)!=length(template)) || (variable_length && !length(x)) || anyNA(x)) stop('Invalid Arbor parameter: ',section,'$',key)
    if (is.numeric(template) && (!is.numeric(x) || any(!is.finite(x)))) stop('Nonfinite Arbor parameter: ',section,'$',key)
    if (is.logical(template) && !is.logical(x)) stop('Expected logical Arbor parameter: ',section,'$',key)
    if (is.character(template) && !is.character(x)) stop('Expected character Arbor parameter: ',section,'$',key)
    if (is.integer(template) && any(x!=floor(x))) stop('Expected integer Arbor parameter: ',section,'$',key)
  }
  if (p$qsm$ransac_tolerance<=0 || p$qsm$min_measurable_radius<0 || p$qsm$min_measurable_dbh<0 ||
      p$path_finder$decimation<=0 || p$path_finder$space_res<=0 || p$path_finder$max_gap<=0 ||
      p$path_finder$k_neighborhood_connectivity<1 || p$path_finder$k_seed_connectivity<1 ||
      p$qsm$skeleton_node_distance<=0 || p$qsm$dbscan_eps_distance<=0 || p$qsm$max_d<=0 ||
      p$qsm$smooth_steps<0 || p$qsm$allometry_scale<=0 || p$global$cut_above_ground<0)
    stop('Arbor distances, counts and fitting settings are outside their valid ranges.')
  p
}

.cw_inventory_scalar <- function(x,name,zero=FALSE) {
  if (!is.numeric(x) || length(x)!=1L || !is.finite(x) || if(zero) x<0 else x<=0)
    stop(name,' must be a finite ',if(zero)'nonnegative' else 'positive',' number.')
}

.cw_inventory_add <- function(las,values,name,description,type='int') {
  lidR::add_lasattribute_manual(las,values,name,description,type)
}

.cw_inventory_empty <- function() data.frame(
  treeID=integer(),points=integer(),wood_points=integer(),foliage_points=integer(),
  x=numeric(),y=numeric(),ground_z=numeric(),top_z=numeric(),crown_z=numeric(),
  height_m=numeric(),crown_base_m=numeric(),dbh_m=numeric(),dbh_height_m=numeric(),dbh_source=character(),dbh_fit_points=integer(),
  dbh_arc_deg=numeric(),dbh_inlier_pct=numeric(),dbh_tolerance_m=numeric(),qsm_dbh_m=numeric(),
  volume_m3=numeric(),qsm_volume_m3=numeric(),volume_status=character(),cylinders=integer(),in_aoi=logical(),edge_tree=logical(),
  context_edge=logical(),small_tree=logical(),qsm_ok=logical(),included=logical(),
  qsm_codes=character(),qsm_messages=character(),exclusion_reason=character())

.cw_inventory_geometry <- function(las,center,radius,edge_buffer) {
  crs <- sf::st_crs(las)
  if (!is.na(crs)) {
    if (isTRUE(sf::st_is_longlat(crs))) stop('Inventory requires projected meter coordinates, not longitude/latitude.')
    unit <- crs$units_gdal
    if (!is.null(unit) && !is.na(unit) && !tolower(unit) %in% c('metre','meter','metres','meters','m'))
      stop('Inventory coordinates must use meters; found ',unit)
  }
  d <- las@data
  h <- grDevices::chull(d$X,d$Y)
  if(length(h)<3L)stop('The cloud needs a nondegenerate XY footprint.')
  ring <- cbind(d$X[c(h,h[1])],d$Y[c(h,h[1])])
  footprint <- sf::st_sfc(sf::st_polygon(list(ring)),crs=crs)
  safe <- if(edge_buffer>0)sf::st_buffer(footprint,-edge_buffer) else footprint
  circle <- NULL
  if (!is.null(center)) {
    if (!is.numeric(center) || length(center)!=2L || any(!is.finite(center))) stop('plot_center must be c(x,y) in the LAS coordinate system.')
    circle <- sf::st_buffer(sf::st_sfc(sf::st_point(center),crs=crs),radius,nQuadSegs=180L)
  }
  list(footprint=footprint,safe=safe,circle=circle,crs=crs)
}

.cw_inventory_inside <- function(x,y,geometry) {
  if (!length(x)) return(logical())
  if (all(sf::st_is_empty(geometry))) return(rep(FALSE,length(x)))
  points<-sf::st_as_sf(data.frame(x=x,y=y),coords=c('x','y'),crs=sf::st_crs(geometry))
  lengths(sf::st_covered_by(points,geometry))>0L
}

# A compact working cloud prevents Arbor's in-place changes to standard LAS
# attributes from modifying the original semantic result. Ground support is
# sampled from the supplied cloudweaveR HAG surface, never the input's possibly
# unclassified/misleading ASPRS Classification field.
.cw_inventory_work <- function(las,mask) {
  d <- las@data
  wood <- which(mask & d$pred_label %in% c(2L,3L))
  if (!length(wood)) return(NULL)
  context <- which(mask)
  ground <- data.table::data.table(X=d$X[context],Y=d$Y[context],Z=d$Z[context]-d$hag[context])
  gx <- floor((ground$X-min(ground$X))/.2);gy<-floor((ground$Y-min(ground$Y))/.2)
  ground <- ground[!duplicated(data.table::data.table(gx,gy))]
  w <- data.table::data.table(X=d$X[wood],Y=d$Y[wood],Z=d$Z[wood],hag=d$hag[wood],
    Classification=0L,UserData=0L,foliage=0L,pwood=1,cw_row=as.integer(wood))
  g <- data.table::data.table(X=ground$X,Y=ground$Y,Z=ground$Z,hag=0,
    Classification=2L,UserData=1L,foliage=1L,pwood=0,cw_row=0L)
  out <- suppressWarnings(lidR::LAS(data.table::rbindlist(list(w,g)),check=FALSE))
  sf::st_crs(out)<-sf::st_crs(las)
  # Native Arbor requires TLS sensor metadata for seed and instance methods.
  lidR::sensor(out) <- 'tls'
  out
}

.cw_inventory_instances <- function(las,params,mask,foliage_distance,verbose,
    foliage_method="connected",foliage_voxel=.1,foliage_gap=.2,foliage_max_path=5) {
  n <- nrow(las@data);ids<-integer(n);connection<-rep(NA_real_,n)
  work <- .cw_inventory_work(las,mask)
  if(is.null(work))return(list(ids=ids,connection=connection,seeds=NULL,wood=NULL))
  if(verbose)message('[Arbor] Native seed passages on trunk and branches')
  work <- .cw_arbor_passages(work,params)
  wood <- work[work$cw_row>0L]
  rm(work)
  if(verbose)message('[Arbor] Seed finding')
  seeds <- arbor::find_seeds(wood,params=params)
  if(lidR::is.empty(seeds))return(list(ids=ids,connection=connection,seeds=seeds,wood=wood))
  if(verbose)message('[Arbor] Instance segmentation on trunk and branches')
  wood <- arbor::segment_instance(wood,seeds=seeds,params=params)
  # Arbor's low-cluster cleanup may change its working foliage field. Preserve
  # learned semantics; it must not become a second classifier for QSM fitting.
  wood@data$foliage <- rep(0L,nrow(wood@data))
  ids[wood$cw_row] <- as.integer(wood$treeID)
  leaves <- which(mask & las$pred_label==4L & las$hag>=0)
  anchors <- wood[wood$treeID>0L]
  if(length(leaves) && nrow(anchors@data)) {
    if(verbose)message('[Arbor] Attaching foliage to fixed woody instances (maximum ',foliage_distance,' m)')
    # Arbor owns the nearest-neighbor attribute transfer. Coordinates of its
    # chosen anchor let us impose an explicit distance bound without changing IDs.
    for(k in c('X','Y','Z'))anchors@data[[paste0('cw_anchor_',k)]]<-anchors@data[[k]]
    target <- las[seq_len(n)%in%leaves]
    target <- arbor::transfer_attributes(anchors,target,c('treeID','cw_anchor_X','cw_anchor_Y','cw_anchor_Z'))
    distance <- sqrt((target$X-target$cw_anchor_X)^2+(target$Y-target$cw_anchor_Y)^2+(target$Z-target$cw_anchor_Z)^2)
    accepted <- is.finite(distance) & distance<=foliage_distance
    ids[leaves[accepted]] <- as.integer(target$treeID[accepted])
    connection[leaves[accepted]] <- distance[accepted]
    if(foliage_method=='connected') {
      xyz<-as.matrix(target@data[,c('X','Y','Z'),with=FALSE])
      rm(target,anchors)
      attached<-.cw_connect_foliage(xyz,ids[leaves],connection[leaves],
        foliage_voxel,foliage_gap,foliage_max_path,verbose)
      ids[leaves]<-attached$ids;connection[leaves]<-attached$distance
    }
  }
  list(ids=ids,connection=connection,seeds=seeds,wood=wood)
}

#' Reconstruct and measure a cloudweaveR-classified TLS/MLS cloud with Arbor
#' @param las LAS with pred_label, pred_conf and hag.
#' @param arbor_params Complete or partial named Arbor parameter list.
#' @param plot_center Optional c(x,y) plot center, in input coordinates.
#' @param plot_radius Fixed-area plot radius in meters (11.28 by default).
#' @param buffer Context outside the circular plot in meters.
#' @param edge_buffer Exclusion distance from the available cloud footprint.
#' @param dbh_height Breast-height distance along the stem from its ground root.
#' @param min_height,min_dbh Minimum inventory tree height and DBH in meters.
#' @param foliage_distance Maximum direct leaf-to-assigned-wood distance for anchors, in meters.
#' @param foliage_method Connected foliage extension (default) or legacy nearest-wood attachment only.
#' @param foliage_voxel Foliage graph voxel size in meters.
#' @param foliage_gap Maximum gap between foliage voxel representatives (1 to 4 voxel widths).
#' @param foliage_max_path Maximum accumulated foliage-to-wood path length in meters.
#' @param threads Native worker count.
#' @param verbose Emit workflow stage messages. Arbor progress remains enabled.
#' @return List with attributed las, accepted trees, all-tree audit, qsf, seeds and settings.
#' @export
cloudweaver_inventory_las <- function(las,arbor_params=NULL,plot_center=NULL,
    plot_radius=11.28,buffer=10,edge_buffer=buffer,dbh_height=1.37,
    min_height=2,min_dbh=.01,foliage_distance=.5,threads=8L,verbose=TRUE,
    foliage_method=c('connected','nearest'),foliage_voxel=.1,foliage_gap=.2,foliage_max_path=5) {
  if (!inherits(las,'LAS') || lidR::is.empty(las)) stop('A nonempty lidR LAS is required.')
  for(p in c('arbor','sf','data.table'))if(!requireNamespace(p,quietly=TRUE))stop('Missing package: ',p)
  las<-.cloudweaver_confidence_alias(las)
  required<-c('pred_label','pred_conf','hag')
  if(!all(required%in%names(las@data)))stop('cloudweaveR forest pred_label, pred_conf and hag are required.')
  if(any(!las$pred_label%in%0:6) || any(!is.finite(las$hag)))stop('Invalid forest labels or HAG.')
  if(any(!is.finite(las$pred_conf) | las$pred_conf<0 | las$pred_conf>1.00001))stop('Invalid pred_conf.')
  existing<-intersect(c('treeID','tree_included','arbor_status','foliage_link_m'),names(las@data))
  if(length(existing))stop('Inventory fields already exist: ',paste(existing,collapse=', '))
  for(name in c('plot_radius','dbh_height','foliage_distance','threads')).cw_inventory_scalar(get(name),name)
  for(name in c('buffer','edge_buffer','min_height','min_dbh')).cw_inventory_scalar(get(name),name,TRUE)
  if(threads!=floor(threads))stop('threads must be an integer.')
  foliage_method<-match.arg(foliage_method)
  for(name in c('foliage_voxel','foliage_gap','foliage_max_path')).cw_inventory_scalar(get(name),name)
  if(foliage_gap<foliage_voxel||foliage_gap>4*foliage_voxel)stop('foliage_gap must be 1 to 4 foliage_voxel widths.')
  if(foliage_max_path<foliage_distance)stop('foliage_max_path must be at least foliage_distance.')
  params <- .cw_inventory_params(arbor_params)
  geometry <- .cw_inventory_geometry(las,plot_center,plot_radius,edge_buffer)
  old_threads<-lidR::get_lidr_threads();on.exit(lidR::set_lidr_threads(old_threads),add=TRUE)
  lidR::set_lidr_threads(as.integer(threads))
  n<-nrow(las@data);context<-rep(TRUE,n)
  if(!is.null(plot_center))context<-(las$X-plot_center[1])^2+(las$Y-plot_center[2])^2<=(plot_radius+buffer)^2
  ans <- .cw_inventory_instances(las,params,context,foliage_distance,verbose,
    foliage_method,foliage_voxel,foliage_gap,foliage_max_path)
  d<-data.table::data.table(treeID=ans$ids,X=las$X,Y=las$Y,Z=las$Z,hag=las$hag,label=las$pred_label)
  audit<-.cw_inventory_empty();forest<-structure(list(),class=c('qsf','list'));logs<-list()
  if(any(ans$ids>0L)) {
    # These expressions are evaluated by data.table within each native tree ID.
    X<-Y<-Z<-hag<-label<-treeID<-NULL
    audit<-as.data.frame(d[treeID>0L,{
      w<-label%in%c(2L,3L);low<-w & hag<=min(hag[w])+.5
      list(points=.N,wood_points=sum(w),foliage_points=sum(label==4L),
        x=stats::median(X[low]),y=stats::median(Y[low]),ground_z=stats::median((Z-hag)[low]),
        top_z=max(Z),crown_z=if(any(label==4L))min(Z[label==4L]) else NA_real_,
        context_edge=if(is.null(plot_center))FALSE else any(sqrt((X-plot_center[1])^2+(Y-plot_center[2])^2)>=plot_radius+buffer-.1))
    },by='treeID'])
    audit$height_m<-audit$top_z-audit$ground_z
    audit$crown_base_m<-audit$crown_z-audit$ground_z
    audit$dbh_m<-NA_real_;audit$dbh_height_m<-dbh_height;audit$volume_m3<-NA_real_;audit$cylinders<-0L
    audit$dbh_source<-'unavailable';audit$dbh_fit_points<-0L
    audit$dbh_arc_deg<-NA_real_;audit$dbh_inlier_pct<-NA_real_;audit$dbh_tolerance_m<-NA_real_;audit$qsm_dbh_m<-NA_real_
    audit$qsm_ok<-FALSE;audit$qsm_codes<-'';audit$qsm_messages<-''
    wood<-ans$wood
    if(verbose)message('[Arbor] Flagging small trees and scan-edge trees')
    wood<-arbor::flag_small_trees(wood,max_height=min_height)
    small_ids<-unique(wood$treeID[wood$UserData==arbor::ARBORUNDERSTORY])
    if(all(sf::st_is_empty(geometry$safe))) {
      wood@data$UserData<-rep(arbor::ARBORBUFFER,nrow(wood@data))
    } else wood<-arbor::flag_buffer(wood,buffer=geometry$safe)
    edge_ids<-unique(wood$treeID[wood$UserData==arbor::ARBORBUFFER])
    audit$small_tree<-audit$treeID%in%small_ids | audit$height_m<min_height
    audit$edge_tree<-audit$treeID%in%edge_ids
    # QSF excludes flagged instances natively. Buffer neighbors are retained
    # during segmentation; plot inclusion is decided from fitted root coordinates.
    if(any(wood$treeID>0L & wood$UserData==arbor::ARBORTREE)) {
      if(verbose)message('[Arbor] Native QSF; separate Orbicular DBH tolerance cap = ',params$qsm$ransac_tolerance,' m')
      forest<-arbor::qsf(wood,min_height=min_height,params=.cw_arbor_native_params(params))
      logs<-arbor::qsf_log(forest)
      for(j in seq_along(forest)) {
        q<-forest[[j]];id<-as.integer(arbor::qsm_treeid(q));i<-match(id,audit$treeID)
        if(is.na(i))stop('Arbor QSM ID is missing from the instance map.')
        entries<-Filter(function(entry)id%in%entry$treeID,logs)
        codes<-vapply(entries,function(e)if(is.null(e$code)||is.na(e$code))'uncoded' else e$code,character(1))
        audit$qsm_codes[i]<-paste(codes,collapse=';')
        audit$qsm_messages[i]<-paste(arbor::qsm_message(q),collapse=' | ')
        result<-tryCatch({
          frame<-as.data.frame(q)
          if(!nrow(frame))stop('Empty QSM')
          root<-which(!frame$parent_ID%in%frame$cyl_ID)
          if(length(root)!=1L)stop('QSM must have exactly one root')
          axis<-frame[frame$axis_ID==1L,]
          # Native qsm_dbh clamps outside this interval (with a radius-returning
          # endpoint case in Arbor 1.1.5); never silently accept that as DBH.
          if(!nrow(axis)||dbh_height<=min(axis$dist_to_root)||dbh_height>=max(axis$dist_to_root))stop('QSM does not span breast height')
          native_dbh<-arbor::qsm_dbh(q,bh=dbh_height)$dbh
          rows<-which(wood$treeID==id & las$pred_label[wood$cw_row]==2L)
          xyz<-as.matrix(wood@data[rows,c('X','Y','Z'),with=FALSE])
          fit<-.cw_arbor_dbh(q,xyz,dbh_height,params$qsm$ransac_tolerance)
          dbh<-fit$dbh
          volume<-tryCatch(arbor::qsm_volume(q),error=function(e)NA_real_)
          if(length(volume)!=1L || !is.finite(volume) || volume<=0)volume<-NA_real_
          if(length(dbh)!=1L||!is.finite(dbh)||dbh<=0)stop('Invalid measured diameter')
          list(dbh=dbh,volume=volume,root=frame[root,],n=nrow(frame),fit=fit,native_dbh=native_dbh)
        },error=function(e)e)
        if(inherits(result,'error')) {
          audit$qsm_messages[i]<-paste(audit$qsm_messages[i],conditionMessage(result),sep=' | ')
          audit$qsm_codes[i]<-paste(c(codes,'metric_error'),collapse=';')
          next
        }
        audit$x[i]<-result$root$startX;audit$y[i]<-result$root$startY;audit$ground_z[i]<-result$root$startZ
        audit$dbh_source[i]<-'Orbicular trunk cross-section'
        audit$dbh_fit_points[i]<-result$fit$points;audit$dbh_arc_deg[i]<-result$fit$arc
        audit$dbh_inlier_pct[i]<-result$fit$inlier;audit$dbh_tolerance_m[i]<-result$fit$tolerance
        audit$qsm_dbh_m[i]<-result$native_dbh
        audit$dbh_m[i]<-result$dbh;audit$volume_m3[i]<-result$volume;audit$cylinders[i]<-result$n
        # QSM warnings invalidate its volume estimate, not an independently
        # measured trunk DBH. Per-attribute quality is resolved below.
        audit$qsm_ok[i]<-!any(grepl('^(W|E)|^uncoded$',codes))
      }
    }
    audit$height_m<-audit$top_z-audit$ground_z
    audit$crown_base_m<-audit$crown_z-audit$ground_z
    audit$edge_tree<-audit$edge_tree | !.cw_inventory_inside(audit$x,audit$y,geometry$safe)
    audit$in_aoi<-if(is.null(plot_center))rep(TRUE,nrow(audit)) else
      (audit$x-plot_center[1])^2+(audit$y-plot_center[2])^2<=plot_radius^2
    audit<-.cw_inventory_quality(audit,min_height,min_dbh)
    audit<-audit[,names(.cw_inventory_empty())]
    audit<-audit[order(audit$treeID),,drop=FALSE]
  }
  # Original Classification, UserData, coordinates and all learned fields survive.
  out<-las
  included<-ans$ids%in%audit$treeID[audit$included]
  status<-integer(n);status[ans$ids>0L & !included]<-4L
  status[ans$ids%in%audit$treeID[audit$small_tree]]<-2L
  status[ans$ids%in%audit$treeID[!audit$in_aoi|audit$edge_tree|audit$context_edge]]<-3L
  status[ans$ids==0L]<-1L
  out<-.cw_inventory_add(out,ans$ids,'treeID','Wood and foliage tree; 0 none')
  out<-.cw_inventory_add(out,as.integer(included),'tree_included','1 accepted inventory tree','uchar')
  out<-.cw_inventory_add(out,status,'arbor_status','0 valid 1 none 2 low 3 edge 4 fit','uchar')
  out<-.cw_inventory_add(out,ifelse(is.finite(ans$connection),ans$connection,-1),'foliage_link_m','Foliage path to wood m; -1 none','float')
  settings<-list(arbor_version=as.character(utils::packageVersion('arbor')),arbor_params=params,
    plot_center=plot_center,plot_radius=if(is.null(plot_center))NULL else plot_radius,
    plot_area_m2=if(is.null(plot_center))as.numeric(sf::st_area(geometry$safe)) else pi*plot_radius^2,
    buffer=buffer,edge_buffer=edge_buffer,dbh_height=dbh_height,min_height=min_height,min_dbh=min_dbh,
    foliage_distance=foliage_distance,foliage_method=foliage_method,
    foliage_voxel=foliage_voxel,foliage_gap=foliage_gap,foliage_max_path=foliage_max_path,
    foliage_connection=if(foliage_method=='connected')
      'Fixed Arbor nearest-wood anchors plus bounded foliage-only voxel shortest paths; existing IDs never reassigned' else
      'Arbor nearest-assigned-wood transfer, bounded by foliage_distance; no foliage chains',
    foliage_link_definition='Path length to assigned wood in meters (direct for initial anchors); -1 for non-foliage or unassigned points',
    height_definition='Highest assigned wood/attached-foliage Z minus fitted QSM ground-root Z',
    crown_base_definition='Lowest attached class-4 Z minus fitted QSM ground-root Z; geometric live-crown proxy',
    dbh_definition='Native Orbicular fit to learned trunk points at the native QSM breast-height plane; tolerance controlled by cloudweaveR R adapter'
    ,qsm_fitting='Unmodified Arbor QSM fitting tolerance; DBH adapter tolerance does not change native QSM cylinders or volume',
    volume_definition='Arbor total QSM cylinder volume: measured, interpolated and modeled sections',
    scan_edge_definition='Stem base within edge_buffer of convex hull of available semantic points; interior coverage holes are not detected')
  if(verbose)message('Inventory: ',sum(audit$included),' accepted; ',sum(!audit$included),' excluded/review trees.')
  list(las=out,trees=audit[audit$included,,drop=FALSE],audit=audit,qsf=forest,
    seeds=ans$seeds,qsf_log=logs,settings=settings)
}

#' Raw TLS/MLS LAS/LAZ to an Arbor inventory
#' @param input Raw point-cloud path (LAS, LAZ, PTX, TXT, PLY or PCD).
#' @param model Forest checkpoint path or loaded cloudweaveR model.
#' @param output_dir New output directory.
#' @param device Torch device for semantics.
#' @param batch_size,max_points cloudweaveR prediction controls.
#' @param output_format Attributed point-cloud format: laz or las.
#' @param ground_method Ground classifier for forest voxel inference. PTD is the default.
#' @param cache_prepared Save the full prepared cloud in the semantic work directory.
#' @param ivf Apply the forest isolated-voxel filter. FALSE retains isolated points.
#' @param write_semantic Also write a separate semantic-only LAZ.
#' @param write_cloudcompare Write the inventory cloud and accepted-tree DBH bands and labels to a native BIN.
#' @param ... Inventory controls passed to cloudweaver_inventory_las.
#' @return Inventory list, plus output paths and stage timings.
#' @export
cloudweaver_inventory_file <- function(input,model,output_dir,device='cuda',
    batch_size=16L,max_points=120000000,output_format=c('laz','las'),...,
    ground_method=c('ptd','csf'),cache_prepared=FALSE,write_semantic=FALSE,write_cloudcompare=FALSE,ivf=FALSE) {
  ivf<-.cloudweaver_ivf_flag(ivf)
  ground_method<-match.arg(ground_method)
  stopifnot(is.logical(write_semantic),length(write_semantic)==1L,!is.na(write_semantic))
  stopifnot(is.logical(write_cloudcompare),length(write_cloudcompare)==1L,!is.na(write_cloudcompare))
  if(write_cloudcompare) exe <- .cw_cloudcompare()
  output_format<-match.arg(output_format)
  input<-normalizePath(input,winslash='/',mustWork=TRUE)
  if(length(input)!=1L)stop('input must be one point-cloud file.')
  .cw_input_ext(input)
  if(length(output_dir)!=1L || is.na(output_dir)||!nzchar(output_dir))stop('output_dir is required.')
  if(dir.exists(output_dir)&&length(list.files(output_dir,all.files=TRUE,no..=TRUE)))stop('Choose a new or empty output directory.')
  controls<-list(...)
  unknown<-setdiff(names(controls),setdiff(names(formals(cloudweaver_inventory_las)),'las'))
  if(length(unknown)||(length(controls)&&(is.null(names(controls))||any(!nzchar(names(controls)))||anyDuplicated(names(controls)))))stop('Unknown, duplicate or unnamed inventory controls: ',paste(unknown,collapse=', '))
  params<-.cw_inventory_params(controls$arbor_params)
  controls$arbor_params<-params
  started<-proc.time()[['elapsed']]
  checkpoint<-if(is.character(model))normalizePath(model,winslash='/',mustWork=TRUE) else NULL
  if(!is.null(checkpoint))model<-cloudweaver_load_model(checkpoint,device=device)
  if(!identical(model$config$family,'forest_tls_mls'))stop('Only a forest TLS/MLS checkpoint can produce an Arbor inventory.')
  loaded<-proc.time()[['elapsed']]
  dir.create(output_dir,recursive=TRUE,showWarnings=FALSE)
  output_dir<-normalizePath(output_dir,winslash='/',mustWork=TRUE)
  stem<-tools::file_path_sans_ext(basename(input))
  paths<-list(las=file.path(output_dir,paste0(stem,'_inventory.',output_format)),
    trees=file.path(output_dir,'trees.csv'),audit=file.path(output_dir,'trees-audit.csv'),
    semantics=if(write_semantic)file.path(output_dir,paste0(stem,'_semantic.laz')) else NULL,
    cloudcompare=if(write_cloudcompare)file.path(output_dir,paste0(stem,'_measures.bin')) else NULL,
    qsf=file.path(output_dir,'forest-qsf.rds'),manifest=file.path(output_dir,'inventory.rds'),
    timings=file.path(output_dir,'timings.csv'),point_diagnostics=file.path(output_dir,'point-diagnostics.rds'))
  verbose<-if(is.null(controls$verbose))TRUE else controls$verbose
  if(verbose)message('[cloudweaveR] Raw-file semantics and native HAG')
  las<-cloudweaver_predict_file(input,model,output=paths$semantics,ground_method=ground_method,cache_prepared=cache_prepared,ivf=ivf,
    work_dir=file.path(output_dir,'semantic-work'),batch_size=batch_size,max_points=max_points,
    threads=if(is.null(controls$threads))8L else controls$threads)
  predicted<-proc.time()[['elapsed']]
  ans<-do.call(cloudweaver_inventory_las,c(list(las=las),controls))
  measured<-proc.time()[['elapsed']]
  if(verbose)message('[cloudweaveR] Writing attributed points, tree lists and QSM audit')
  .cloudweaver_save_point_diagnostics(ans$las,paths$point_diagnostics)
  .cloudweaver_publish_las(ans$las,paths$las,stage_dir=file.path(output_dir,'publish-stage'),overwrite=FALSE)
  utils::write.csv(ans$trees,paths$trees,row.names=FALSE,na='')
  utils::write.csv(ans$audit,paths$audit,row.names=FALSE,na='')
  saveRDS(ans$qsf,paths$qsf)
  saveRDS(ans$settings,file.path(output_dir,'parameters.rds'))
  jsonlite::write_json(ans$settings,file.path(output_dir,'parameters.json'),auto_unbox=TRUE,pretty=TRUE,digits=16)
  saveRDS(ans$seeds,file.path(output_dir,'seeds.rds'))
  saveRDS(ans$qsf_log,file.path(output_dir,'arbor-qsf-log.rds'))
  # Preserve the native cylinder geometry for independent volume review.
  if(length(ans$qsf)) {
    cylinders<-data.table::rbindlist(lapply(seq_along(ans$qsf),function(i) {
      q<-ans$qsf[[i]];frame<-as.data.frame(q);frame$treeID<-rep(as.integer(arbor::qsm_treeid(q)),nrow(frame));frame
    }),fill=TRUE)
    utils::write.csv(cylinders,file.path(output_dir,'qsm-cylinders.csv'),row.names=FALSE)
  }
  if(write_cloudcompare) .cw_inventory_scene(ans,paths$las,paths$cloudcompare,exe)
  finished<-proc.time()[['elapsed']]
  timing<-data.frame(stage=c('model_load','semantic_including_io','arbor_inventory','export','total'),
    seconds=c(loaded-started,predicted-loaded,measured-predicted,finished-measured,finished-started))
  utils::write.csv(timing,paths$timings,row.names=FALSE)
  record<-list(completed=TRUE,input=input,checkpoint=checkpoint,
    checkpoint_sha256=if(is.null(checkpoint))NULL else digest::digest(file=checkpoint,algo='sha256'),
    package=as.character(utils::packageVersion('cloudweaveR')),settings=ans$settings,
    ground_method=ground_method,ivf=ivf,cache_prepared=cache_prepared,write_semantic=write_semantic,
    paths=paths,timings=timing,accepted_trees=nrow(ans$trees),review_trees=sum(!ans$audit$included))
  saveRDS(record,paths$manifest)
  ans$paths<-paths;ans$timings<-timing
  ans
}
