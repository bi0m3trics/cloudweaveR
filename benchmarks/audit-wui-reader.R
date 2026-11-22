source('C:/GitHubRepos/scansect_github/.codex-cloudweaver/arbor-work/audit-wui-tensors.R')
root<-'E:/lidar_temp/cloudweaverR-work/wui-geometry12-raw-audit'
schema<-model$config$feature_schema
old<-get('.dales_read_feature_data',ns)('E:/lidar_temp/DALESObjects/dales-work/shape12-balanced-10-v1/features/train/5080_54435_new.las',schema$names,schema=schema)
reader<-cloudweaverR:::pointnext_las_reader(file.path(root,'fresh-features.las'),schema$names)
mx<-rep(0,12);total<-rep(0,12);over<-rep(0,12);n<-0
repeat {b<-reader(32768L);if(is.null(b))break;i<-as.integer(b$id);delta<-abs(b$features-as.matrix(old[i,schema$names,with=FALSE]));mx<-pmax(mx,apply(delta,2,max));total<-total+colSums(delta);over<-over+colSums(delta>1e-5);n<-n+nrow(delta)}
report<-data.frame(feature=schema$names,max_abs=mx,mean_abs=total/n,fraction_over_1e_5=over/n)
write.csv(report,file.path(root,'inference-reader-parity.csv'),row.names=FALSE);print(report)
