test_that('large forest crops preserve original neighbor and tie ordering', {
  # Golden results from the original sorted-array collector, including lattice
  # ties, duplicate points, off-cloud queries, the heap threshold and k > n.
  golden <- readRDS(test_path('fixtures', 'knn-original-golden.rds'))
  index <- .Call('pn_forest_knn_index', golden$points, PACKAGE='cloudweaverR')
  for (case in golden$cases) {
    actual <- .Call('pn_forest_knn_query_xyz', index, case$query, case$k, PACKAGE='cloudweaverR')
    expect_identical(actual, case$ids)
    center <- which(rowSums(abs(sweep(golden$points, 2, case$query))) == 0)[1]
    if (!is.na(center)) {
      expect_identical(.Call('pn_forest_knn_query', index, as.integer(center), case$k,
                             PACKAGE='cloudweaverR'), case$ids)
    }
  }
})

test_that('forest neighbors match exhaustive distances when there are no ties', {
  set.seed(836)
  p <- matrix(runif(900), ncol=3)
  index <- .Call('pn_forest_knn_index', p, PACKAGE='cloudweaverR')
  p <- .Call('pn_forest_knn_coordinates', index, PACKAGE='cloudweaverR')
  q <- c(.23,.41,.89)
  expected <- order(rowSums(sweep(p,2,q)^2))[1:128]
  expect_identical(.Call('pn_forest_knn_query_xyz',index,q,128L,PACKAGE='cloudweaverR'), expected)
})
