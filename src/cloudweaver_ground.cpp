#include <Rcpp.h>
#include "nanoflann.h"
#include <algorithm>
#include <array>
#include <cmath>
#include <numeric>
#include <vector>
#include <memory>

// cloudweaveR replaces an equal-height candidate with the first matching row of
// the latest input chunk. Preserve that detail as well as sorted XY-cell order.
extern "C" SEXP pn_ground_candidates(SEXP points_, SEXP eligible_, SEXP resolution_, SEXP maximum_, SEXP chunk_) {
 BEGIN_RCPP
 Rcpp::NumericMatrix p(points_); Rcpp::LogicalVector eligible(eligible_);
 int n=p.nrow(),chunk=Rcpp::as<int>(chunk_);double r=Rcpp::as<double>(resolution_),limit=Rcpp::as<double>(maximum_);
 if(p.ncol()!=3||n<3||eligible.size()!=n||chunk<1||!std::isfinite(r)||r<=0||limit<1)Rcpp::stop("Invalid ground sampling inputs");
 double ox=p(0,0),oy=p(0,1),mx=ox,my=oy;
 for(int i=0;i<n;i++){for(int j=0;j<3;j++)if(!std::isfinite(p(i,j)))Rcpp::stop("Nonfinite ground coordinate");ox=std::min(ox,p(i,0));oy=std::min(oy,p(i,1));mx=std::max(mx,p(i,0));my=std::max(my,p(i,1));}
 size_t nx=0,ny=0;
 for(int i=0;i<12;i++){nx=(size_t)std::floor((mx-ox)/r)+1;ny=(size_t)std::floor((my-oy)/r)+1;if((double)nx*ny<=limit)break;r*=std::sqrt((double)nx*ny/limit)*1.001;}
 if((double)nx*ny>limit)Rcpp::stop("Ground grid exceeds memory ceiling");
 std::vector<int> owner(nx*ny,-1);
 for(int i=0;i<n;i++){
  if(i%65536==0)Rcpp::checkUserInterrupt();
  if(eligible[i]!=TRUE)continue;
  size_t x=std::min(nx-1,(size_t)std::floor((p(i,0)-ox)/r)),y=std::min(ny-1,(size_t)std::floor((p(i,1)-oy)/r));
  int &o=owner[y*nx+x];if(o<0||p(i,2)<p(o,2)||(p(i,2)==p(o,2)&&i/chunk>o/chunk))o=i;
 }
 std::vector<int> ids;for(int i:owner)if(i>=0)ids.push_back(i);
 Rcpp::NumericMatrix out(ids.size(),3);Rcpp::IntegerVector rows(ids.size());
 for(size_t j=0;j<ids.size();j++){rows[j]=ids[j]+1;out(j,0)=p(ids[j],0)-ox;out(j,1)=p(ids[j],1)-oy;out(j,2)=p(ids[j],2);}
 return Rcpp::List::create(Rcpp::Named("xyz")=out,Rcpp::Named("rows")=rows,Rcpp::Named("origin")=Rcpp::NumericVector::create(ox,oy),Rcpp::Named("resolution")=r,Rcpp::Named("grid_cells")=(double)owner.size());
 END_RCPP
}

namespace ground {
struct Node {double lo[2],hi[2];int begin,end,left=-1,right=-1;};
struct Tin {
 std::vector<std::array<double,3>> p;std::vector<std::array<int,3>> tri;std::vector<int> order;std::vector<Node> nodes;
 size_t kdtree_get_point_count()const{return p.size();}
 double kdtree_get_pt(size_t i,size_t j)const{return p[i][j];}
 template<class B>bool kdtree_get_bbox(B&)const{return false;}
 using Tree=nanoflann::KDTreeSingleIndexAdaptor<nanoflann::L2_Simple_Adaptor<double,Tin>,Tin,2,size_t>;
 std::unique_ptr<Tree> tree;
 int build(int begin,int end){
  Node node;node.begin=begin;node.end=end;
  for(int a=0;a<2;a++){node.lo[a]=INFINITY;node.hi[a]=-INFINITY;for(int k=begin;k<end;k++)for(int v:tri[order[k]]){node.lo[a]=std::min(node.lo[a],p[v][a]);node.hi[a]=std::max(node.hi[a],p[v][a]);}}
  int id=nodes.size();nodes.push_back(node);
  if(end-begin>8){int axis=(node.hi[1]-node.lo[1]>node.hi[0]-node.lo[0]),mid=(begin+end)/2;
   std::nth_element(order.begin()+begin,order.begin()+mid,order.begin()+end,[&](int a,int b){double x=0,y=0;for(int v:tri[a])x+=p[v][axis];for(int v:tri[b])y+=p[v][axis];return x<y;});
   int left=build(begin,mid),right=build(mid,end);nodes[id].left=left;nodes[id].right=right;
  }return id;
 }
 bool interpolate(int id,double x,double y,double& z)const{
  const Node& node=nodes[id];if(x<node.lo[0]-1e-10||x>node.hi[0]+1e-10||y<node.lo[1]-1e-10||y>node.hi[1]+1e-10)return false;
  if(node.left>=0)return interpolate(node.left,x,y,z)||interpolate(node.right,x,y,z);
  for(int k=node.begin;k<node.end;k++){
   const auto&t=tri[order[k]];const auto&a=p[t[0]];const auto&b=p[t[1]];const auto&c=p[t[2]];
   double ax=a[0]-c[0],ay=a[1]-c[1],bx=b[0]-c[0],by=b[1]-c[1],d=ax*by-bx*ay;
   if(d==0)continue;
   double u=(by*(x-c[0])-bx*(y-c[1]))/d,v=(ax*(y-c[1])-ay*(x-c[0]))/d,w=1-u-v;
   if(u>=-2.23e-14&&v>=-2.23e-14&&w>=-2.23e-14){z=u*a[2]+v*b[2]+w*c[2];return true;}
  }return false;
 }
};
}
extern "C" SEXP pn_ground_tin(SEXP vertices_,SEXP triangles_){BEGIN_RCPP
 Rcpp::NumericMatrix p(vertices_);Rcpp::IntegerMatrix t(triangles_);
 if(p.ncol()!=3||p.nrow()<3||t.ncol()!=3||t.nrow()<1)Rcpp::stop("Invalid terrain triangulation");
 Rcpp::XPtr<ground::Tin> tin(new ground::Tin(),true);
 for(int i=0;i<p.nrow();i++){std::array<double,3> v{{p(i,0),p(i,1),p(i,2)}};for(double x:v)if(!std::isfinite(x))Rcpp::stop("Nonfinite terrain vertex");tin->p.push_back(v);}
 for(int i=0;i<t.nrow();i++){std::array<int,3> v{{t(i,0)-1,t(i,1)-1,t(i,2)-1}};for(int x:v)if(x<0||x>=p.nrow())Rcpp::stop("Invalid triangle vertex");tin->tri.push_back(v);}
 tin->order.resize(t.nrow());std::iota(tin->order.begin(),tin->order.end(),0);tin->nodes.reserve(t.nrow()*2);tin->build(0,t.nrow());
 tin->tree.reset(new ground::Tin::Tree(2,*tin,nanoflann::KDTreeSingleIndexAdaptorParams(16)));tin->tree->buildIndex();return tin;
 END_RCPP}
extern "C" SEXP pn_ground_interpolate(SEXP tin_,SEXP query_,SEXP workers_){BEGIN_RCPP
 Rcpp::XPtr<ground::Tin> tin(tin_);Rcpp::NumericMatrix q(query_);int n=q.nrow(),threads=Rcpp::as<int>(workers_);
 if(q.ncol()!=2||threads<1)Rcpp::stop("Expected XY queries and positive workers");
 for(double x:q)if(!std::isfinite(x))Rcpp::stop("Nonfinite terrain query");
 Rcpp::NumericVector out(n);double* z=REAL(out);long long outside=0;
 #pragma omp parallel for num_threads(threads) reduction(+:outside) schedule(static)
 for(int i=0;i<n;i++){double x=q(i,0),y=q(i,1),h;if(!tin->interpolate(0,x,y,h)){double pt[2]={x,y},distance;size_t index;tin->tree->knnSearch(pt,1,&index,&distance);h=tin->p[index][2];outside++;}z[i]=h;}
 out.attr("outside")=(double)outside;return out;
 END_RCPP}

// Round through float32 at the same boundaries as the NumPy/LAS pipeline.
extern "C" SEXP pn_float32(SEXP values_){BEGIN_RCPP
 Rcpp::NumericVector v(values_),out=Rcpp::clone(v);for(R_xlen_t i=0;i<v.size();i++)out[i]=(double)(float)v[i];return out;
 END_RCPP}
extern "C" SEXP pn_cloudweaver_center(SEXP points_){BEGIN_RCPP
 Rcpp::NumericMatrix p(points_),out(p.nrow(),p.ncol());if(p.ncol()!=3||p.nrow()<1)Rcpp::stop("Expected N x 3 crop");
 for(int j=0;j<3;j++){float mean=0;for(int i=0;i<p.nrow();i++)mean+=(float)p(i,j);mean/=(float)p.nrow();for(int i=0;i<p.nrow();i++)out(i,j)=(double)((float)p(i,j)-mean);}return out;
 END_RCPP}
