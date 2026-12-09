test_that("TXT accepts headerless XYZ and named fields without reordering rows", {
  skip_if_not_installed("lidR")
  path <- tempfile(fileext=".txt")
  writeLines(c("3 2 1","1 4 2"),path)
  read_cloud <- getFromNamespace(".cw_read_cloud","cloudweaveR")
  las <- read_cloud(path)
  expect_equal(las$X,c(3,1))
  expect_equal(las$Intensity,c(0L,0L))
  writeLines(c("z,y,x,red,green,blue,intensity","3,2,1,2200,2000,900,201"),path)
  las <- read_cloud(path)
  expect_equal(las$X,1)
  expect_equal(las$R,2200)
  expect_equal(las$Intensity,201)
  writeLines(c("X Y Z unknown","1 2 3 4"),path)
  expect_error(read_cloud(path),"Unknown")
})

test_that("the CloudCompare scene contains actual named tree labels and band geometry", {
  skip_if_not_installed("lidR")
  exe <- tryCatch(cloudweaveR:::.cw_cloudcompare(),error=function(e)NULL)
  skip_if(is.null(exe),"CloudCompare is optional")
  folder <- tempfile("scene with spaces ")
  dir.create(folder)
  cloud <- file.path(folder,"inventory points.las")
  lidR::writeLAS(lidR::LAS(data.frame(X=c(1,2),Y=c(2,3),Z=c(3,4))),cloud)
  scene <- file.path(folder,"display.bin")
  cloudweaveR:::.cw_measure_scene(cloud,data.frame(treeID=7L,dbh_m=.34),
    data.frame(x=1,y=2,z=3,nx=0,ny=0,nz=1),scene,exe)
  bytes <- readBin(scene,"raw",file.size(scene))
  contains_name <- function(s) {
    key <- iconv(s,to="UTF-16BE",toRaw=TRUE)[[1]]
    length(grepRaw(key,bytes,fixed=TRUE))>0L
  }
  expect_identical(rawToChar(bytes[1:4]),"CCB2")
  expect_true(contains_name("Tree_7_DBH_34.0cm"))
  expect_true(contains_name("DBH_bands"))
})
test_that("CloudCompare imports station grids and point-cloud interchange formats", {
  skip_if_not_installed("lidR")
  skip_if(is.null(tryCatch(cloudweaveR:::.cw_cloudcompare(),error=function(e)NULL)))
  folder <- tempfile("cloud inputs ")
  dir.create(folder)
  xyz <- c("100 200 3","101 201 4","102 202 5","103 203 6")
  formats <- list(
    ply=c("ply","format ascii 1.0","element vertex 4","property float x","property float y",
          "property float z","end_header",xyz),
    pcd=c("VERSION 0.7","FIELDS x y z","SIZE 4 4 4","TYPE F F F","COUNT 1 1 1",
          "WIDTH 4","HEIGHT 1","POINTS 4","DATA ascii",xyz),
    ptx=c("2","2","0 0 0","1 0 0","0 1 0","0 0 1","1 0 0 0","0 1 0 0",
          "0 0 1 0","0 0 0 1",paste(xyz,"0.5")))
  for (ext in names(formats)) {
    path <- file.path(folder,paste0("sample.",ext))
    writeLines(formats[[ext]],path)
    las <- cloudweaveR:::.cw_read_cloud(path)
    order <- order(las$X)
    expect_equal(las$X[order],100:103)
    expect_equal(las$Y[order],200:203)
    expect_equal(las$Z[order],3:6)
  }
})
