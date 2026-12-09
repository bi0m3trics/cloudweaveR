#include <Rcpp.h>
#include <unordered_map>
#include <array>
#include <algorithm>
#include <numeric>
#include <cmath>
#include <cstdint>
#include <climits>
struct VoxelKey {
 std::array<long long,3> p;
 bool operator==(const VoxelKey& b) const {return p==b.p;}
};
struct VoxelHash {
 size_t operator()(const VoxelKey& k) const {
  size_t h=0;for(auto x:k.p)h^=std::hash<long long>{}(x)+0x9e3779b9+(h<<6)+(h>>2);return h;
 }
};
extern "C" SEXP pn_voxel_sample(SEXP points,SEXP size,SEXP offset) {
 BEGIN_RCPP
 Rcpp::NumericMatrix xyz(points);Rcpp::NumericVector origin(offset);
 double width=Rcpp::as<double>(size);int n=xyz.nrow();
 if(xyz.ncol()!=3||n<1||origin.size()!=3||!std::isfinite(width)||width<=0)Rcpp::stop("Expected nonempty N x 3 coordinates, positive voxel size and length-three origin");
 for(double v:origin)if(!std::isfinite(v))Rcpp::stop("Voxel origin must be finite");
 std::unordered_map<VoxelKey,int,VoxelHash> table;
 std::vector<int> reps,counts;std::vector<double> distances;
 Rcpp::IntegerVector mapping(n);
 for(int i=0;i<n;++i) {
  if(i%65536==0)Rcpp::checkUserInterrupt();
  VoxelKey key;double distance=0;
  for(int j=0;j<3;++j) {
   double q=(xyz(i,j)-origin[j])/width;
   if(!std::isfinite(q)||std::abs(q)>9e15)Rcpp::stop("Coordinates outside finite, exactly representable voxel grid");
   key.p[j]=static_cast<long long>(std::floor(q));
   double d=q-(static_cast<double>(key.p[j])+0.5);distance+=d*d;
  }
  auto found=table.emplace(key,static_cast<int>(reps.size()));int id=found.first->second;
  if(found.second){reps.push_back(i);counts.push_back(0);distances.push_back(distance);}
  else if(distance<distances[id]){reps[id]=i;distances[id]=distance;}
  ++counts[id];mapping[i]=id;
 }
 int m=static_cast<int>(reps.size());std::vector<int> order,inverse(m);order.reserve(m);
 // Scan original rows to order representatives without a K log K sort.
 for(int i=0;i<n;++i)if(reps[mapping[i]]==i)order.push_back(mapping[i]);
 Rcpp::IntegerVector representatives(m),occupancy(m);
 for(int j=0;j<m;++j){inverse[order[j]]=j;representatives[j]=reps[order[j]]+1;occupancy[j]=counts[order[j]];}
 double max_distance=0;
 for(int i=0;i<n;++i){int id=mapping[i];double d=0;for(int j=0;j<3;++j){double t=xyz(i,j)-xyz(reps[id],j);d+=t*t;}max_distance=std::max(max_distance,std::sqrt(d));mapping[i]=inverse[id]+1;}
 return Rcpp::List::create(Rcpp::Named("representative")=representatives,Rcpp::Named("map")=mapping,Rcpp::Named("counts")=occupancy,Rcpp::Named("max_distance")=max_distance);
 END_RCPP
}

// Reproduce the frozen cloudweaveR forest voxel cache: X/Y/HAG coordinates are
// localized to the source minima in float32, keys use floor(local / width +
// 1e-6), the first source row occupies each voxel, and representatives are
// returned in globally sorted key order.
extern "C" SEXP pn_cloudweaver_voxel_sample(SEXP x_,SEXP y_,SEXP hag_,SEXP size_) {
 BEGIN_RCPP
 Rcpp::NumericVector x(x_),y(y_),hag(hag_);const R_xlen_t n=x.size();
 float width=(float)Rcpp::as<double>(size_);
 if(n<1||y.size()!=n||hag.size()!=n||!std::isfinite(width)||width<=0)
  Rcpp::stop("Expected equal nonempty X, Y, HAG vectors and positive voxel size");
 double origin[3]={x[0],y[0],hag[0]},maximum[3]={x[0],y[0],hag[0]};
 for(R_xlen_t i=0;i<n;i++){
  if(i%65536==0)Rcpp::checkUserInterrupt();double value[3]={x[i],y[i],hag[i]};
  for(int c=0;c<3;c++){
   if(!std::isfinite(value[c]))Rcpp::stop("cloudweaveR voxel coordinates must be finite");
   origin[c]=std::min(origin[c],value[c]);maximum[c]=std::max(maximum[c],value[c]);
  }
 }
 uint64_t dims[3],space=1;
 for(int c=0;c<3;c++){
  double cells=std::floor((maximum[c]-origin[c])/(double)width+1e-6)+1;
  if(!std::isfinite(cells)||cells<1||cells>(double)UINT64_MAX)
   Rcpp::stop("cloudweaveR voxel dimensions exceed uint64 range");
  dims[c]=(uint64_t)cells;
  if(dims[c]&&space>UINT64_MAX/dims[c])Rcpp::stop("cloudweaveR voxel key space exceeds uint64 range");
  space*=dims[c];
 }
 auto key_at=[&](R_xlen_t i){
  double source[3]={x[i],y[i],hag[i]};uint64_t q[3];
  for(int c=0;c<3;c++){
   float local=(float)(source[c]-origin[c]);double cell=std::floor(local/width+1e-6f);
   if(cell<0||cell>=(double)dims[c])Rcpp::stop("Coordinate falls outside computed cloudweaveR voxel grid");
   q[c]=(uint64_t)cell;
  }
  return (q[0]*dims[1]+q[1])*dims[2]+q[2];
 };
 std::unordered_map<uint64_t,R_xlen_t> table;
 table.reserve((size_t)std::min<R_xlen_t>(n,n/2+1));
 for(R_xlen_t i=0;i<n;i++){
  if(i%65536==0)Rcpp::checkUserInterrupt();table.emplace(key_at(i),i);
 }
 std::vector<std::pair<uint64_t,R_xlen_t>> ordered;ordered.reserve(table.size());
 for(const auto& item:table)ordered.push_back(item);
 std::sort(ordered.begin(),ordered.end(),[](const auto& a,const auto& b){return a.first<b.first;});
 if(ordered.size()>(size_t)INT_MAX)Rcpp::stop("cloudweaveR voxel count exceeds R integer indexing");
 Rcpp::IntegerVector representatives(ordered.size());Rcpp::NumericVector keys(ordered.size());
 for(size_t i=0;i<ordered.size();i++){
  keys[i]=(double)ordered[i].first;representatives[i]=(int)ordered[i].second+1;
  table[ordered[i].first]=(R_xlen_t)i;
 }
 Rcpp::IntegerVector mapping(n);double max_distance=0;
 for(R_xlen_t i=0;i<n;i++){
  if(i%65536==0)Rcpp::checkUserInterrupt();auto found=table.find(key_at(i));
  if(found==table.end())Rcpp::stop("Internal cloudweaveR voxel mapping failure");
  int id=(int)found->second;mapping[i]=id+1;R_xlen_t rep=ordered[id].second;
  double dx=x[i]-x[rep],dy=y[i]-y[rep],dz=hag[i]-hag[rep];
  max_distance=std::max(max_distance,std::sqrt(dx*dx+dy*dy+dz*dz));
 }
 return Rcpp::List::create(
  Rcpp::Named("representative")=representatives,Rcpp::Named("map")=mapping,
  Rcpp::Named("keys")=keys,
  Rcpp::Named("origin")=Rcpp::NumericVector::create(origin[0],origin[1],origin[2]),
  Rcpp::Named("dims")=Rcpp::NumericVector::create((double)dims[0],(double)dims[1],(double)dims[2]),
  Rcpp::Named("voxel_size")=(double)width,Rcpp::Named("max_distance")=max_distance);
 END_RCPP
}

extern "C" SEXP pn_ivf_keep(SEXP points,SEXP size,SEXP maximum_neighbors) {
 BEGIN_RCPP
 Rcpp::NumericMatrix xyz(points);double width=Rcpp::as<double>(size);
 int limit=Rcpp::as<int>(maximum_neighbors);int n=xyz.nrow();
 if(xyz.ncol()!=3||n<1||!std::isfinite(width)||width<=0||limit<0)
  Rcpp::stop("Expected nonempty N x 3 coordinates, positive resolution and nonnegative max_neighbors");
 std::array<double,3> origin{{xyz(0,0),xyz(0,1),xyz(0,2)}};
 for(int i=0;i<n;++i)for(int j=0;j<3;++j){
  double value=xyz(i,j);if(!std::isfinite(value))Rcpp::stop("IVF coordinates must be finite");
  origin[j]=std::min(origin[j],value);
 }
 std::unordered_map<VoxelKey,long long,VoxelHash> counts;
 std::vector<VoxelKey> keys(n);
 counts.reserve(static_cast<size_t>(n/2+1));
 for(int i=0;i<n;++i){
  if(i%65536==0)Rcpp::checkUserInterrupt();
  VoxelKey key;for(int j=0;j<3;++j){
   double q=(xyz(i,j)-origin[j])/width;
   if(!std::isfinite(q)||std::abs(q)>9e15)Rcpp::stop("IVF grid exceeds exact coordinate range");
   key.p[j]=static_cast<long long>(std::floor(q+1e-9));
  }
  keys[i]=key;++counts[key];
 }
 std::unordered_map<VoxelKey,bool,VoxelHash> keep_voxel;keep_voxel.reserve(counts.size());
 for(const auto& item:counts){
  long long total=0;
  for(int dx=-1;dx<=1&&total<=limit;++dx)
   for(int dy=-1;dy<=1&&total<=limit;++dy)
    for(int dz=-1;dz<=1&&total<=limit;++dz){
     VoxelKey neighbour{{item.first.p[0]+dx,item.first.p[1]+dy,item.first.p[2]+dz}};
     auto found=counts.find(neighbour);if(found!=counts.end())total+=found->second;
    }
  keep_voxel.emplace(item.first,total>limit);
 }
 Rcpp::LogicalVector keep(n);long long retained=0;
 for(int i=0;i<n;++i){keep[i]=keep_voxel.find(keys[i])->second;if(keep[i])++retained;}
 return Rcpp::List::create(
  Rcpp::Named("keep")=keep,
  Rcpp::Named("input_points")=static_cast<double>(n),
  Rcpp::Named("output_points")=static_cast<double>(retained),
  Rcpp::Named("occupied_voxels")=static_cast<double>(counts.size()));
 END_RCPP
}

// Map source coordinates to a cloudweaveR cache's sorted uint64 voxel keys.  The
// float32 localization and epsilon deliberately mirror pointnext_pipeline.py.
extern "C" SEXP pn_cloudweaver_voxel_lookup(
 SEXP x_,SEXP y_,SEXP z_,SEXP keys_,SEXP origin_,SEXP dims_,SEXP size_){BEGIN_RCPP
 Rcpp::NumericVector x(x_),y(y_),z(z_),keys(keys_),origin(origin_),dims(dims_);
 const R_xlen_t n=x.size(),m=keys.size();float width=(float)Rcpp::as<double>(size_);
 if(y.size()!=n||z.size()!=n||m<1||origin.size()!=3||dims.size()!=3||!std::isfinite(width)||width<=0)
  Rcpp::stop("Invalid cloudweaveR voxel lookup inputs");
 uint64_t shape[3];for(int c=0;c<3;c++){
  if(!std::isfinite(origin[c])||!std::isfinite(dims[c])||dims[c]<1||dims[c]!=std::floor(dims[c]))Rcpp::stop("Invalid cloudweaveR voxel grid");
  shape[c]=(uint64_t)dims[c];
 }
 Rcpp::IntegerVector out(n);const double* begin=REAL(keys),*end=begin+m;
 for(R_xlen_t i=0;i<n;i++){
  if(i%65536==0)Rcpp::checkUserInterrupt();double source[3]={x[i],y[i],z[i]};uint64_t q[3];
  for(int c=0;c<3;c++){
   if(!std::isfinite(source[c]))Rcpp::stop("Nonfinite source coordinate in cloudweaveR voxel lookup");
   float local=(float)(source[c]-origin[c]);double cell=std::floor(local/width+1e-6f);
   if(cell<0||cell>=(double)shape[c])Rcpp::stop("Source coordinate falls outside cloudweaveR voxel grid");
   q[c]=(uint64_t)cell;
  }
  uint64_t encoded=(q[0]*shape[1]+q[1])*shape[2]+q[2];
  const double* found=std::lower_bound(begin,end,(double)encoded);
  if(found==end||*found!=(double)encoded)Rcpp::stop("Source point did not match an occupied cloudweaveR voxel");
  out[i]=(int)(found-begin)+1;
 }
 return out;
END_RCPP}
