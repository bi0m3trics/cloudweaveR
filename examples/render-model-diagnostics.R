# Render scientific diagnostics from real cloudweaverR prediction files.
# Source this file and call render_model_diagnostics(); inference is separate.
# Requires lidR and jsonlite from the Windows deployment. No Python required.
render_model_diagnostics <- function(laz, family=c('forest_tls_mls','wui_als'),
                                     output_dir='model-diagnostics', title=NULL,
                                     max_display=350000L, seed=43L) {
  family <- match.arg(family)
  if (!requireNamespace('lidR',quietly=TRUE) || !requireNamespace('jsonlite',quietly=TRUE))
    stop('Activate the cloudweaverR Windows installation first.')
  if (!file.exists(laz)) stop('Prediction LAS/LAZ not found.')
  forest <- family=='forest_tls_mls'
  if (is.null(title)) title <- if(forest) 'Forest TLS/MLS model' else 'WUI ALS model'
  codes <- if(forest)0:6 else 1:8
  names <- if(forest)c('Ground','Low vegetation','Trunk','Branches','Foliage','Coarse woody debris','Miscellaneous') else
    c('Ground','Vegetation','Cars','Trucks','Power lines','Fences','Poles','Buildings')
  colors <- if(forest)c('#B0A18D','#93B758','#DA8836','#8D501F','#176B46','#705057','#735D9F') else
    c('#BBAA8A','#238B62','#EC8A26','#CF4B79','#D3AB13','#557B86','#52B9D1','#7751A8')
  message('Reading prediction for diagnostics: ',laz)
  cloud <- lidR::readLAS(laz)
  d <- cloud@data
  stopifnot(all(c('pred_label','pred_conf','hag')%in%names(d)),
    all(d$pred_label%in%codes),all(is.finite(d$pred_conf)),all(d$pred_conf>=0 & d$pred_conf<=1.00001))
  n <- nrow(d)
  counts <- as.numeric(table(factor(d$pred_label,levels=codes)))
  legend <- data.frame(code=codes,name=names,color=colors,points=counts,percent=100*counts/n)
  stats <- list(family=family,input_prediction=basename(laz),points=n,
    confidence_mean=mean(d$pred_conf),confidence_median=median(d$pred_conf),
    fraction_confidence_below_0_6=mean(d$pred_conf<.6),
    hag_quantiles=as.list(setNames(as.numeric(quantile(d$hag,c(0,.5,.95,.995,1),na.rm=TRUE)),c('minimum','median','p95','p99_5','maximum'))),
    displayed_points=min(n,max_display),sample_seed=seed,
    note='Predictions without reference labels; confidence and class shares are not accuracy measures.')
  withheld_field <- grep('withheld',names(d),ignore.case=TRUE,value=TRUE)
  stats$withheld_points <- if(length(withheld_field))sum(as.logical(d[[withheld_field[1]]]),na.rm=TRUE) else 0L
  if(forest) {
    stopifnot('foliage_prob'%in%names(d))
    stats$foliage_probability_mean <- mean(d$foliage_prob)
  }
  set.seed(seed)
  ids <- if(n>max_display)sort(sample.int(n,max_display)) else seq_len(n)
  p <- as.data.frame(d[ids,c('X','Y','Z','hag','pred_label','pred_conf'),with=FALSE])
  bounds <- lapply(d[,c('X','Y','Z'),with=FALSE],range)
  rm(d,cloud);gc()
  origin <- vapply(bounds,function(x)x[1],numeric(1))
  p$X <- p$X-origin['X'];p$Y <- p$Y-origin['Y'];p$Z <- p$Z-origin['Z']
  if(forest) {
    theta <- pi/6
    x <- p$X*cos(theta)-p$Y*sin(theta)
    depth <- p$X*sin(theta)+p$Y*cos(theta)
    y <- p$Z+depth*.30
    order_ids <- order(depth,p$Z)
  } else {
    x <- p$X;y <- p$Y;order_ids <- order(p$Z)
  }
  hag_max <- max(1,ceiling(stats$hag_quantiles$p99_5))
  hag_pal <- grDevices::hcl.colors(256,'Spectral',rev=TRUE)
  conf_pal <- grDevices::hcl.colors(256,'Inferno')
  ramp <- function(v,max=1) pmin(256L,pmax(1L,floor(255*pmin(max,pmax(0,v))/max)+1L))
  plot_colors <- list(hag_pal[ramp(p$hag,hag_max)],colors[match(p$pred_label,codes)],conf_pal[ramp(p$pred_conf)])
  dir.create(output_dir,recursive=TRUE,showWarnings=FALSE)
  stem <- if(forest)'forest-model-diagnostics' else 'wui-model-diagnostics'
  utils::write.csv(legend,file.path(output_dir,paste0(stem,'-classes.csv')),row.names=FALSE)
  jsonlite::write_json(stats,file.path(output_dir,paste0(stem,'-summary.json')),auto_unbox=TRUE,pretty=TRUE,digits=8)
  png(file.path(output_dir,paste0(stem,'.png')),width=2400,height=1330,res=150,type='cairo')
  on.exit(dev.off(),add=TRUE)
  par(bg='white',fg='#173A32',family='sans',col.axis='#63716C',col.lab='#173A32')
  bounds_x<-range(x);bounds_y<-range(y)
  panel <- function(index,label,sub,col) {
    left <- .025+(index-1)*.326
    par(fig=c(left,left+.31,.34,.83),mar=c(2,1,2,1),new=index>1)
    plot(x,y,type='n',axes=FALSE,asp=1,xlab='',ylab='',xlim=bounds_x,ylim=bounds_y)
    points(x[order_ids],y[order_ids],pch=if(forest)'.'else 16,
           cex=if(forest).65 else .18,col=col[order_ids])
    if(!forest) {
      axis(1,at=c(0,500,1000),labels=c('0','500','1,000'),cex.axis=.75,tck=-.015)
      axis(2,at=c(0,500,1000),labels=c('0','500','1,000'),cex.axis=.75,tck=-.015,las=1)
    }
    mtext(label,3,line=.8,font=2,cex=1.05,col='#143D31')
    if(forest)mtext(sub,1,line=1.25,cex=.67,col='#65726D')
  }
  panel(1,'Height above ground','Terrain-relative height (meters)',plot_colors[[1]])
  panel(2,if(forest)'Seven forest classes' else 'Eight WUI classes','pred_label: learned semantic class',plot_colors[[2]])
  panel(3,'Prediction confidence','pred_conf: winning-class probability',plot_colors[[3]])
  par(fig=c(0,1,0,1),mar=c(0,0,0,0),new=TRUE)
  plot.new();plot.window(xlim=c(0,1),ylim=c(0,1))
  text(.035,.962,title,adj=0,font=2,cex=1.9,col='#073C2E')
  subtitle <- if(forest)'forest_tls_mls  |  ScanSect 2,000-epoch forest weights  |  30 x 30 meter longleaf scan' else
    'wui_als  |  Trained on DALES  |  USGS Coconino ALS: 1 x 1 kilometer tile'
  text(.035,.925,subtitle,adj=0,cex=.94,col='#617168')
  segments(.035,.897,.965,.897,col='#BCD2C5',lwd=1.2)
  colorbar <- function(x0,x1,y0,y1,palette,left,right,label) {
    xx<-seq(x0,x1,length.out=length(palette)+1)
    rect(xx[-length(xx)],y0,xx[-1],y1,col=palette,border=NA)
    text(x0,y0-.018,left,adj=0,cex=.70,col='#617168')
    text(x1,y0-.018,right,adj=1,cex=.70,col='#617168')
    text((x0+x1)/2,y1+.018,label,cex=.76,col='#173A32')
  }
  colorbar(.055,.30,.280,.291,hag_pal,'0',paste0(hag_max,'+ m'),sprintf('HAG (color scale capped at %d meters)',hag_max))
  colorbar(.705,.95,.280,.291,conf_pal,'0','1','Higher score does not guarantee a correct label')
  text(.50,.294,'Class shares below use every output point',cex=.77,col='#617168')
  for(i in seq_along(codes)) {
    column<-if(i<=4)0 else 1
    row<-if(i<=4)i else i-4
    xx<-.05+column*.48;yy<-.23-(row-1)*.036
    rect(xx,yy-.007,xx+.009,yy+.007,col=colors[i],border=NA)
    text(xx+.016,yy,sprintf('%d  %s',codes[i],names[i]),adj=0,cex=.86,col='#173A32')
    text(xx+.42,yy,sprintf('%s points  (%.2f%%)',format(counts[i],big.mark=',',scientific=FALSE,trim=TRUE),legend$percent[i]),adj=1,cex=.80,col='#617168')
  }
  text(.5,.061,sprintf('%s output points  |  mean confidence %.3f  |  %.2f%% below 0.60',
    format(n,big.mark=',',scientific=FALSE),stats$confidence_mean,100*stats$fraction_confidence_below_0_6),cex=.87,col='#173A32')
  text(.5,.028,sprintf('Sampled display (%s points); predictions, not reference labels. %s',
    format(nrow(p),big.mark=','),if(forest)'Foliage probability is a separate forest output.' else 'ALS intensity declared uint16; no separate foliage class.'),cex=.74,col='#617168')
  message('Wrote ',file.path(output_dir,paste0(stem,'.png')))
  invisible(stats)
}
