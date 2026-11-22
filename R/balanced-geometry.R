pointnext_geometry_balanced <- function(xyz,queries=xyz,neighborhood=1,cell_size=.2,origin=c(0,0,0),threads=8L) {
 xyz<-as.matrix(xyz);queries<-as.matrix(queries)
 if(!is.numeric(xyz)||!is.numeric(queries)||ncol(xyz)!=3L||ncol(queries)!=3L||!nrow(xyz)||!nrow(queries))stop('xyz and queries must be nonempty numeric N x 3 matrices')
 if(length(neighborhood)==1L)neighborhood<-rep(neighborhood,3)
 if(length(neighborhood)!=3L||any(!is.finite(neighborhood))||any(neighborhood<=0)||length(cell_size)!=1L||!is.finite(cell_size)||cell_size<=0||any(cell_size>neighborhood)||length(origin)!=3L||any(!is.finite(origin))||length(threads)!=1L||!is.finite(threads)||threads<1||threads!=as.integer(threads))stop('Invalid physical neighborhood, weighting cell, origin or threads')
 storage.mode(xyz)<-'double';storage.mode(queries)<-'double'
 .Call('pn_balanced_geometry',xyz,queries,as.double(neighborhood),as.double(cell_size),as.double(origin),as.integer(threads),PACKAGE='cloudweaverR')
}
pointnext_shape_schema <- function(neighborhood=1,cell_size=.2,origin=c(0,0,0)) {
 if(length(neighborhood)==1L)neighborhood<-rep(neighborhood,3)
 invisible(pointnext_geometry_balanced(matrix(0,1,3),neighborhood=neighborhood,cell_size=cell_size,origin=origin,threads=1))
 schema<-pointnext_dales_schema(include_intensity=TRUE)
 schema$names<-c(schema$names,'Linearity','Planarity','Sphericity');schema$center<-c(schema$center,0,0,0);schema$scale<-c(schema$scale,1,1,1);schema$units<-c(schema$units,rep('unitless',3))
 schema$geometry<-list(method='balanced_cube',version=1L,neighborhood=as.double(neighborhood),cell_size=cell_size,origin=as.double(origin),weighting='inverse_cell_count_within_query',minimum_cells=3L,invalid='zero features/normals with auxiliary validity flags',normal_orientation='positive Z; canonical horizontal sign')
 schema
}

# Numerical implementation identity is separate from the trained feature schema.
# Changing boundary handling must invalidate cached raw-LAS geometry.
.cloudweaver_geometry_runtime <- function(schema) {
 if(identical(schema$geometry$method,'balanced_cube'))
  list(version=2L,boundary_tolerance_m=1e-8) else NULL
}
