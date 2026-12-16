test_that('reference streaming flushes bounded crop batches and covers every point', {
  seen<-integer()
  local_mocked_bindings(.model_signature=function(model)'reference-queue-fixture',
    .predict_batch=function(model,batches) {
      seen<<-c(seen,length(batches))
      lapply(batches,function(b)cbind(rep(.25,nrow(b$xyz)),rep(.75,nrow(b$xyz))))
    },.package='cloudweaveR')
  xyz<-cbind(seq(.01,.99,length.out=700),.5,0)
  for(spatial in c(FALSE,TRUE)) {
    seen<-integer();offset<-0L
    reader<-function(n) {
      if(offset==nrow(xyz))return(NULL)
      ids<-seq.int(offset+1L,min(offset+n,nrow(xyz)));offset<<-max(ids)
      list(id=as.double(ids),xyz=xyz[ids,,drop=FALSE],features=matrix(1,length(ids),1))
    }
    contract<-if(spatial)list(version=1L,mode='core_context',core_size=1,
      crop_radius=2,core_budget=128L,context_pool_size=256L,seed=42L)else NULL
    model<-list(config=list(classes=c(2L,7L),in_channels=1L,feature_schema=list(names='feature'),
      crop_point_budget=256L,crop_contract=contract))
    report<-cloudweaveR:::predict_pointnext_stream(model,reader,tempfile(),'queue-fixture',
      tile_size=1,halo=0,point_budget=256L,overlap=0,read_points=111L,
      memory_budget_mb=64,batch_size=2L,probabilities=TRUE,crop_contract=contract,
      spatial_votes=if(spatial)2L else 1L,spatial_engine='reference')
    output<-read.csv(report$output)
    expect_equal(nrow(output),700)
    expect_equal(output$point_id,seq_len(700))
    expect_true(all(output$label==7L))
    expect_true(all(output$coverage==if(spatial)2L else 1L))
    expect_equal(output$probability_1,rep(.25,700))
    expect_equal(output$probability_2,rep(.75,700))
    expect_true(all(seen<=2L));expect_true(any(seen==2L))
  }
})
