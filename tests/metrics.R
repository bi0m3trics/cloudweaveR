library(cloudweaverR)
m<-cloudweaverR:::pointnext_metrics(c('a','a','b','b',NA),c('a','b','b','b','a'),c('a','b'))
stopifnot(m$accuracy==.75,m$confusion[1,2]==1,m$per_class$IoU[2]==2/3)
stopifnot(inherits(try(pointnext_dataset(list(),sites='bad'),silent=TRUE),'try-error'))
