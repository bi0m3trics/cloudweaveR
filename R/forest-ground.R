# Raw-file cloudweaveR terrain contract, implemented in R/C++ without Python.
.cloudweaver_forest_preprocessing <- function() list(
 version=4L, ground_backend='lidR',
 ivf_resolution=.01, ivf_max_neighbors=1L,
 candidate_resolution=.05, max_candidate_cells=5000000L,
 exclude_classification=c(7L,18L), chunk_size=2000000L,
 csf=list(sloop_smooth=FALSE,class_threshold=.2,cloth_resolution=.1,
          rigidness=1L,iterations=500L,time_step=.65),
 tin_resolution=.1, ground_threshold=.2, below_ground_tolerance=.15,
 clamp_hag=TRUE, reset_classification=FALSE,
 triangulation='Qhull Qt Qbb Qc Qz Q12', edge_fallback='nearest_ground')

.cloudweaver_preprocess_raw_forest <- function(las,threads=8L,settings=.cloudweaver_forest_preprocessing(),ground_method=c('ptd','csf'),ivf=FALSE) {
 ground_method<-match.arg(ground_method)
 .cloudweaver_require_las(las)
 if(!requireNamespace('geometry',quietly=TRUE))stop('Install geometry for native cloudweaveR preprocessing')
 if(!identical(settings,.cloudweaver_forest_preprocessing()))stop('Unsupported cloudweaveR raw preprocessing settings')
 threads<-.cloudweaver_scalar_integer(threads,'threads')
 input_points<-nrow(las@data)
 ivf<-.cloudweaver_ivf_flag(ivf)
 message('Native cloudweaveR IVF ',if(ivf)'enabled' else 'disabled',': ',input_points,' source points')
 las<-.cloudweaver_apply_ivf(las,ivf,settings$ivf_resolution,settings$ivf_max_neighbors)
 ivf<-attr(las,'cloudweaver_ivf')
 xyz<-as.matrix(las@data[,c('X','Y','Z'),with=FALSE])
 eligible<-!las@data$Classification%in%settings$exclude_classification
 candidates<-.Call('pn_ground_candidates',xyz,eligible,settings$candidate_resolution,as.double(settings$max_candidate_cells),settings$chunk_size,PACKAGE='cloudweaveR')
 message('Native forest ',toupper(ground_method),': ',nrow(candidates$xyz),' candidates at ',format(candidates$resolution,digits=16),' m')
 pts<-candidates$xyz
 cloud<-lidR::LAS(data.frame(X=pts[,1],Y=pts[,2],Z=pts[,3]),check=FALSE)
 if(ground_method=="csf") {
  # Pass full-precision candidate positions to the cloth classifier.
  for(i in seq_len(3L)) cloud@data[[c("X","Y","Z")[i]]]<-pts[,i]
  algorithm<-do.call(lidR::csf,settings$csf)
 } else {
  algorithm<-lidR::ptd(res=10,angle=30,distance=2,spacing=.25)
 }
 cloud@data$candidate_row<-seq_len(nrow(pts))
 classified<-lidR::classify_ground(cloud,algorithm,last_returns=FALSE)
 ground<-classified@data$candidate_row[classified@data$Classification==2L]
 ground<-sort(unique(ground));ground_xyz<-candidates$xyz[ground,,drop=FALSE]
 if(nrow(ground_xyz)<3L)stop('Too few ',toupper(ground_method),' ground candidates')
 thin<-.Call('pn_ground_candidates',ground_xyz,rep(TRUE,nrow(ground_xyz)),settings$tin_resolution,1e8,.Machine$integer.max,PACKAGE='cloudweaveR')
 vertices<-ground_xyz[thin$rows,,drop=FALSE]
 message('Native cloudweaveR TIN: ',nrow(vertices),' ground vertices')
 triangles<-geometry::delaunayn(vertices[,1:2],options='Qt Qbb Qc Qz Q12')
 storage.mode(triangles)<-'integer'
 tin<-.Call('pn_ground_tin',vertices,triangles,PACKAGE='cloudweaveR')
 n<-nrow(xyz);hag<-numeric(n);classification<-as.integer(las@data$Classification)
 outside<-negative<-ground_points<-0
 for(start in seq.int(1L,n,by=settings$chunk_size)) {
  ids<-seq.int(start,min(n,start+settings$chunk_size-1L))
  xy<-sweep(xyz[ids,1:2,drop=FALSE],2,candidates$origin,'-')
  terrain<-.Call('pn_ground_interpolate',tin,xy,threads,PACKAGE='cloudweaveR')
  signed<-xyz[ids,3]-terrain
  outside<-outside+attr(terrain,'outside');negative<-negative+sum(signed<0)
  is_ground<-signed>=-settings$below_ground_tolerance & signed<=settings$ground_threshold
  classification[ids[is_ground]]<-2L;ground_points<-ground_points+sum(is_ground)
  hag[ids]<-.Call('pn_float32',pmax(signed,0),PACKAGE='cloudweaveR')
  message('Native cloudweaveR HAG: ',tail(ids,1),' / ',n)
 }
 las@data<-data.table::copy(las@data);las@data[['Classification']]<-classification
 if('hag'%in%names(las@data))las<-lidR::remove_lasattribute(las,'hag')
 las<-lidR::add_lasattribute_manual(las,hag,'hag','Height above cloudweaveR ground TIN','float')
 attr(las,'cloudweaver_preprocessing')<-list(ground_method=ground_method,settings=settings,input_points=input_points,points=n,ivf=ivf,
  candidates=nrow(candidates$xyz),candidate_resolution=candidates$resolution,
  candidate_origin=candidates$origin,classified_ground_candidates=length(ground),tin_vertices=nrow(vertices),
  outside_tin=outside,negative_before_clamp=negative,ground_points=ground_points)
 las
}
