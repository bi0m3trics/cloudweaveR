#include <Rcpp.h>
#include <RcppEigen.h>
#include <unordered_map>
#include <array>
#include <vector>
#include <cmath>
#include <limits>
#include "nanoflann.h"
#ifdef _OPENMP
#include <omp.h>
#endif
namespace balanced {
struct Key {std::array<long long,3> p;bool operator==(const Key& b)const{return p==b.p;}};
struct Hash {size_t operator()(const Key& k)const{size_t h=0;for(auto v:k.p)h^=std::hash<long long>{}(v)+0x9e3779b9+(h<<6)+(h>>2);return h;}};
struct Cloud {const Rcpp::NumericMatrix& x;size_t kdtree_get_point_count()const{return x.nrow();}double kdtree_get_pt(size_t i,size_t j)const{return x(i,j);}template<class T>bool kdtree_get_bbox(T&)const{return false;}};
using Tree=nanoflann::KDTreeSingleIndexAdaptor<nanoflann::L2_Simple_Adaptor<double,Cloud>,Cloud,3,size_t>;
struct Buffer {std::vector<int> count,touched;std::vector<size_t> inside;std::vector<nanoflann::ResultItem<size_t,double>> found;explicit Buffer(size_t n):count(n,0){}};
}
extern "C" SEXP pn_balanced_geometry(SEXP points,SEXP queries,SEXP sides,SEXP cell_size,SEXP offset,SEXP workers) {
 BEGIN_RCPP
 Rcpp::NumericMatrix x(points),q(queries);Rcpp::NumericVector side(sides),origin(offset);
 int n=x.nrow(),m=q.nrow(),threads=Rcpp::as<int>(workers);double cell=Rcpp::as<double>(cell_size);
 if(x.ncol()!=3||q.ncol()!=3||n<1||m<1||side.size()!=3||origin.size()!=3||threads<1||!std::isfinite(cell)||cell<=0)Rcpp::stop("Invalid balanced geometry coordinates, cell size or threads");
 double half[3],radius=0;for(int c=0;c<3;++c){if(!std::isfinite(side[c])||side[c]<=0||cell>side[c]||!std::isfinite(origin[c]))Rcpp::stop("Positive neighborhood sides must be at least cell_size; origin must be finite");half[c]=side[c]/2;radius+=half[c]*half[c];}
 if(!std::isfinite(radius))Rcpp::stop("Neighborhood dimensions exceed finite distance range");
 // Treat sub-10-nanometer boundary roundoff consistently for local and projected
 // meter coordinates. Include the same tolerance in the KD radius and cube.
 constexpr double boundary_tolerance=1e-8;
 radius=0;for(int c=0;c<3;++c)radius+=(half[c]+boundary_tolerance)*(half[c]+boundary_tolerance);
 radius=std::nextafter(radius,std::numeric_limits<double>::infinity());
 for(double v:x) {
  if(!std::isfinite(v)) Rcpp::stop("Nonfinite geometry coordinates");
 }
 for(double v:q) {
  if(!std::isfinite(v)) Rcpp::stop("Nonfinite geometry queries");
 }
 std::vector<int> cells(n);size_t nc=0;
 {std::unordered_map<balanced::Key,int,balanced::Hash> table;
 for(int i=0;i<n;++i){if(i%65536==0)Rcpp::checkUserInterrupt();balanced::Key k;for(int c=0;c<3;++c){double v=(x(i,c)-origin[c])/cell;if(!std::isfinite(v)||std::abs(v)>9e15)Rcpp::stop("Geometry grid exceeds exact coordinate range");k.p[c]=static_cast<long long>(std::floor(v+boundary_tolerance/cell));}auto p=table.emplace(k,static_cast<int>(table.size()));cells[i]=p.first->second;}nc=table.size();}
 balanced::Cloud cloud{x};balanced::Tree tree(3,cloud,nanoflann::KDTreeSingleIndexAdaptorParams(16));tree.buildIndex();
 std::vector<balanced::Buffer> buffers;buffers.reserve(threads);for(int t=0;t<threads;++t)buffers.emplace_back(nc);
 Rcpp::NumericMatrix result(m,11);double* out=REAL(result);
 for(int begin=0;begin<m;begin+=262144) {
  int end=std::min(m,begin+262144);
  #pragma omp parallel for num_threads(threads) schedule(static)
  for(int i=begin;i<end;++i) {
   int thread=0;
   #ifdef _OPENMP
   thread=omp_get_thread_num();
   #endif
   auto& b=buffers[thread];b.found.clear();b.inside.clear();b.touched.clear();double query[3]={q(i,0),q(i,1),q(i,2)};
   tree.radiusSearch(query,radius,b.found,nanoflann::SearchParameters(0,false));
   for(const auto& candidate:b.found){size_t j=candidate.first;if(std::abs(x(j,0)-query[0])>half[0]+boundary_tolerance||std::abs(x(j,1)-query[1])>half[1]+boundary_tolerance||std::abs(x(j,2)-query[2])>half[2]+boundary_tolerance)continue;int id=cells[j];if(b.count[id]++==0)b.touched.push_back(id);b.inside.push_back(j);}
   out[i+7*m]=b.inside.size();out[i+8*m]=b.touched.size();
   if(b.inside.size()>=3&&b.touched.size()>=3) {
    Eigen::Vector3d mean=Eigen::Vector3d::Zero();Eigen::Matrix3d second=Eigen::Matrix3d::Zero();
    for(size_t j:b.inside){double w=1.0/b.count[cells[j]];Eigen::Vector3d d(x(j,0)-query[0],x(j,1)-query[1],x(j,2)-query[2]);mean+=w*d;second.noalias()+=w*d*d.transpose();}
    double mass=b.touched.size();mean/=mass;Eigen::Matrix3d covariance=second/mass-mean*mean.transpose();
    Eigen::SelfAdjointEigenSolver<Eigen::Matrix3d> solver;solver.compute(covariance,Eigen::ComputeEigenvectors);
    if(solver.info()==Eigen::Success) {
     auto value=solver.eigenvalues();double l1=std::max(0.0,value[2]),l2=std::max(0.0,value[1]),l3=std::max(0.0,value[0]);
     if(l1>1e-14) {
      auto clamp=[](double a){return std::max(0.0,std::min(1.0,a));};
      out[i]=clamp((l1-l2)/l1);out[i+m]=clamp((l2-l3)/l1);out[i+2*m]=clamp(l3/l1);out[i+3*m]=clamp((l1-l3)/l1);out[i+9*m]=1;
      if(l2-l3>1e-10*l1) {Eigen::Vector3d normal=solver.eigenvectors().col(0);int horizontal=std::abs(normal[0])>=std::abs(normal[1])?0:1;if(normal[2]<0||(std::abs(normal[2])<1e-12&&normal[horizontal]<0))normal=-normal;for(int c=0;c<3;++c)out[i+(4+c)*m]=normal[c];out[i+10*m]=1;}
     }
    }
   }
   for(int id:b.touched)b.count[id]=0;
  }
  Rcpp::checkUserInterrupt();
 }
 Rcpp::colnames(result)=Rcpp::CharacterVector::create("Linearity","Planarity","Sphericity","Anisotropy","Nx","Ny","Nz","NeighborCount","OccupiedCells","GeometryValid","NormalValid");return result;
 END_RCPP
}
