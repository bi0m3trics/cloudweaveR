# Raw-file ScanSect terrain contract, implemented in R/C++ without Python.
.cloudweaver_scansect_preprocessing <- function() list(
 version=3L, csf_backend='CSF-1.1.7-openmp',
 csf_threads=as.integer(Sys.getenv('OMP_NUM_THREADS',as.character(parallel::detectCores(logical=TRUE)))),
 ivf_resolution=.01, ivf_max_neighbors=1L,
 candidate_resolution=.05, max_candidate_cells=5000000L,
 exclude_classification=c(7L,18L), chunk_size=2000000L,
 csf=list(sloop_smooth=FALSE,class_threshold=.2,cloth_resolution=.1,
          rigidness=1L,iterations=500L,time_step=.65),
 tin_resolution=.1, ground_threshold=.2, below_ground_tolerance=.15,
 clamp_hag=TRUE, reset_classification=FALSE,
 triangulation='Qhull Qt Qbb Qc Qz Q12', edge_fallback='nearest_ground')

cloudweaver_preprocess_scansect <- function(las,threads=8L,settings=.cloudweaver_scansect_preprocessing()) {
 .cloudweaver_require_las(las)
 if(!requireNamespace('geometry',quietly=TRUE))stop('Install geometry for native ScanSect preprocessing')
 if(!identical(settings,.cloudweaver_scansect_preprocessing()))stop('Unsupported ScanSect raw preprocessing settings')
 threads<-.cloudweaver_scalar_integer(threads,'threads')
 input_points<-nrow(las@data)
 message('Native ScanSect IVF: ',input_points,' source points')
 las<-cloudweaver_isolated_voxel_filter(las,settings$ivf_resolution,settings$ivf_max_neighbors)
 ivf<-attr(las,'cloudweaver_ivf')
 xyz<-as.matrix(las@data[,c('X','Y','Z'),with=FALSE])
 eligible<-!las@data$Classification%in%settings$exclude_classification
 candidates<-.Call('pn_ground_candidates',xyz,eligible,settings$candidate_resolution,as.double(settings$max_candidate_cells),settings$chunk_size,PACKAGE='cloudweaverR')
 message('Native ScanSect CSF: ',nrow(candidates$xyz),' candidates at ',format(candidates$resolution,digits=16),' m')
 ground<-.Call('pn_scansect_csf',candidates$xyz,c(settings$csf,list(threads=settings$csf_threads)),PACKAGE='cloudweaverR')
 ground<-sort(unique(ground));ground_xyz<-candidates$xyz[ground,,drop=FALSE]
 if(nrow(ground_xyz)<3L)stop('Too few CSF ground candidates')
 thin<-.Call('pn_ground_candidates',ground_xyz,rep(TRUE,nrow(ground_xyz)),settings$tin_resolution,1e8,.Machine$integer.max,PACKAGE='cloudweaverR')
 vertices<-ground_xyz[thin$rows,,drop=FALSE]
 message('Native ScanSect TIN: ',nrow(vertices),' ground vertices')
 triangles<-geometry::delaunayn(vertices[,1:2],options='Qt Qbb Qc Qz Q12')
 storage.mode(triangles)<-'integer'
 tin<-.Call('pn_ground_tin',vertices,triangles,PACKAGE='cloudweaverR')
 n<-nrow(xyz);hag<-numeric(n);classification<-as.integer(las@data$Classification)
 outside<-negative<-ground_points<-0
 for(start in seq.int(1L,n,by=settings$chunk_size)) {
  ids<-seq.int(start,min(n,start+settings$chunk_size-1L))
  xy<-sweep(xyz[ids,1:2,drop=FALSE],2,candidates$origin,'-')
  terrain<-.Call('pn_ground_interpolate',tin,xy,threads,PACKAGE='cloudweaverR')
  signed<-xyz[ids,3]-terrain
  outside<-outside+attr(terrain,'outside');negative<-negative+sum(signed<0)
  is_ground<-signed>=-settings$below_ground_tolerance & signed<=settings$ground_threshold
  classification[ids[is_ground]]<-2L;ground_points<-ground_points+sum(is_ground)
  hag[ids]<-.Call('pn_float32',pmax(signed,0),PACKAGE='cloudweaverR')
  message('Native ScanSect HAG: ',tail(ids,1),' / ',n)
 }
 las@data<-data.table::copy(las@data);las@data[['Classification']]<-classification
 if('hag'%in%names(las@data))las<-lidR::remove_lasattribute(las,'hag')
 las<-lidR::add_lasattribute_manual(las,hag,'hag','Height above ScanSect-compatible ground TIN','float')
 attr(las,'cloudweaver_preprocessing')<-list(settings=settings,input_points=input_points,points=n,ivf=ivf,
  candidates=nrow(candidates$xyz),candidate_resolution=candidates$resolution,
  candidate_origin=candidates$origin,classified_ground_candidates=length(ground),tin_vertices=nrow(vertices),
  outside_tin=outside,negative_before_clamp=negative,ground_points=ground_points)
 las
}
