# cloudweaveR 0.3.9. Source this script, then call inventory_laz_file().
# Activate before requesting Arbor defaults or loading Torch in this R session.
cloudweaver_installation <- Sys.getenv('CLOUDWEAVER_HOME',file.path(
  Sys.getenv('LOCALAPPDATA'),'cloudweaveR','0.3.9'))
activation <- file.path(cloudweaver_installation,'activate.R')
if(file.exists(activation)) source(activation)

inventory_laz_file <- function(input,output_dir,
    installation_dir=cloudweaver_installation,
    model=file.path(installation_dir,'models','forest_tls_mls','best.pt'),
    arbor_params=NULL,plot_center=NULL,plot_radius=11.28,buffer=10,
    edge_buffer=buffer,dbh_height=1.37,min_height=2,min_dbh=.01,
    foliage_distance=.5,device='cuda',threads=8L,batch_size=16L,
    output_format='laz',verbose=TRUE,foliage_method='connected',
    foliage_voxel=.1,foliage_gap=.2,foliage_max_path=5,
    ground_method=c('ptd','csf'),cache_prepared=FALSE,write_semantic=FALSE,write_cloudcompare=FALSE,ivf=FALSE) {
  if(!requireNamespace('cloudweaveR',quietly=TRUE) ||
     utils::packageVersion('cloudweaveR')<'0.3.9')
    stop('Install cloudweaveR 0.3.9 and source its activate.R first.')
  cloudweaveR::cloudweaver_inventory_file(input,model,output_dir,
    device=device,batch_size=batch_size,output_format=output_format,
    ground_method=match.arg(ground_method),cache_prepared=cache_prepared,write_semantic=write_semantic,
    write_cloudcompare=write_cloudcompare,ivf=ivf,
    arbor_params=arbor_params,plot_center=plot_center,plot_radius=plot_radius,
    buffer=buffer,edge_buffer=edge_buffer,dbh_height=dbh_height,
    min_height=min_height,min_dbh=min_dbh,foliage_distance=foliage_distance,
    threads=threads,verbose=verbose,foliage_method=foliage_method,
    foliage_voxel=foliage_voxel,foliage_gap=foliage_gap,foliage_max_path=foliage_max_path)
}

# Example: replace paths and plot center with your own. All distances are meters.
# p <- cloudweaveR::cloudweaver_arbor_parameters()
# p$qsm$ransac_tolerance <- 0.01 # DBH adapter only; native QSM volume unchanged
# p$qsm$min_measurable_radius <- 0.005
# result <- inventory_laz_file('D:/lidar/plot.laz','D:/results/plot-inventory',
#   plot_center=c(500000,4000000),plot_radius=11.28,buffer=10,edge_buffer=2,
#   arbor_params=p)
# print(result$trees)
