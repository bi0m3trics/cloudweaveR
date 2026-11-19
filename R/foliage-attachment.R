# Extend only missing foliage IDs. Arbor's woody IDs and its bounded nearest-wood
# assignments are immutable anchors, including where two crowns touch.
.cw_connect_foliage <- function(xyz,ids,distance,voxel,gap,max_path,verbose=FALSE) {
  if(!length(ids)||!any(ids>0L)||!any(ids==0L))return(list(ids=ids,distance=distance))
  sampled<-cloudweaver_voxel_sample(xyz,voxel_size=voxel,origin=c(0,0,0))
  if(verbose)message('[CloudWeaver] Connected foliage: ',length(sampled$representative),
    ' voxels; gap <= ',gap,' m; path <= ',max_path,' m')
  graph<-.Call('pn_foliage_graph',xyz,sampled$map,sampled$representative,
    as.integer(ids),as.double(distance),as.double(voxel),as.double(gap),
    as.double(max_path),PACKAGE='cloudweaverR')
  # Bound temporary allocations for full-resolution TLS clouds.
  filled<-0L
  for(start in seq.int(1L,length(ids),by=1000000L)) {
    rows<-seq.int(start,min(length(ids),start+999999L))
    rows<-rows[ids[rows]==0L]
    node<-sampled$map[rows]
    eligible<-graph$treeID[node]>0L
    rows<-rows[eligible];node<-node[eligible]
    if(!length(rows))next
    offset<-sqrt(rowSums((xyz[rows,,drop=FALSE]-xyz[sampled$representative[node],,drop=FALSE])^2))
    path<-graph$distance[node]+offset
    keep<-is.finite(path)&path<=max_path
    ids[rows[keep]]<-graph$treeID[node[keep]]
    distance[rows[keep]]<-path[keep]
    filled<-filled+sum(keep)
  }
  if(verbose)message('[CloudWeaver] Attached ',filled,' additional foliage points; ',
    sum(ids==0L),' remain unassigned')
  list(ids=ids,distance=distance)
}
