#include <Rcpp.h>
#include <fstream>
#include <filesystem>
#include <cstring>
#include <array>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <limits>
#include <RcppEigen.h>
#include "nanoflann.h"
#include "stable_knn_result.h"
#ifdef _OPENMP
#include <omp.h>
#endif
using namespace Rcpp;
namespace dales {
template<class T>T get(const char* p){T x;std::memcpy(&x,p,sizeof(x));return x;}
template<class T>void set(char* p,T x){std::memcpy(p,&x,sizeof(x));}
void text(char* p,const std::string& s,size_t n){std::memcpy(p,s.data(),std::min(n,s.size()));}
}
extern "C" SEXP pn_dales_convert(SEXP input,SEXP output,SEXP scale_){BEGIN_RCPP
 using namespace dales;double scale=as<double>(scale_);if(!std::isfinite(scale)||scale<=0)stop("invalid LAS scale");
 std::ifstream in(std::filesystem::u8path(as<std::string>(input)),std::ios::binary);if(!in)stop("Cannot open PLY");
 std::string line;bool binary=false,ended=false;uint64_t n=0;std::vector<std::string> props;
 while(std::getline(in,line)){if(!line.empty()&&line.back()==13)line.pop_back();if(line=="format binary_little_endian 1.0")binary=true;if(line.rfind("element ",0)==0){std::istringstream stream(line);std::string a,b;stream>>a>>b>>n;}if(line.rfind("property ",0)==0)props.push_back(line);if(line=="end_header"){ended=true;break;}}
 std::vector<std::string> expected={"property float x","property float y","property float z","property int intensity","property int sem_class","property int ins_class"};
 if(!binary||!ended||props!=expected||n<1||n>UINT32_MAX)stop("Unsupported DALES PLY schema/count; expected XYZ float32 + intensity/sem_class/ins_class int32");
 std::ofstream out(std::filesystem::u8path(as<std::string>(output)),std::ios::binary|std::ios::trunc);if(!out)stop("Cannot create LAS");
 constexpr int header=227,vlr=54,extra=4*192,record=40;std::vector<char> h(header+vlr+extra,0);
 text(h.data(),"LASF",4);h[24]=1;h[25]=2;text(h.data()+26,"DALES local coordinates",32);text(h.data()+58,"cloudweaveR native conversion",32);set<uint16_t>(h.data()+94,header);set<uint32_t>(h.data()+96,h.size());set<uint32_t>(h.data()+100,1);h[104]=0;set<uint16_t>(h.data()+105,record);set<uint32_t>(h.data()+107,n);set<uint32_t>(h.data()+111,n);
 text(h.data()+header+2,"LASF_Spec",16);set<uint16_t>(h.data()+header+18,4);set<uint16_t>(h.data()+header+20,extra);text(h.data()+header+22,"DALES original labels and point IDs",32);
 const char* names[]={"SemClass","InsClass","RawIntensity","PointID"};const char* descriptions[]={"DALES original semantic class","DALES original instance class","Original PLY int32 intensity","Original 1-based PLY record"};
 for(int j=0;j<4;j++){char* e=h.data()+header+vlr+j*192;e[2]=(j==3?10:6);text(e+4,names[j],32);text(e+160,descriptions[j],32);}
 out.write(h.data(),h.size());std::vector<char> source(24*65536),dest(record*65536);std::array<double,3> lo={INFINITY,INFINITY,INFINITY},hi={-INFINITY,-INFINITY,-INFINITY},origin={0,0,0};std::array<double,9> hist={};double imin=INFINITY,imax=-INFINITY;
 for(uint64_t start=0;start<n;start+=65536){Rcpp::checkUserInterrupt();size_t take=std::min<uint64_t>(65536,n-start);in.read(source.data(),take*24);if((size_t)in.gcount()!=take*24)stop("Truncated PLY");std::fill(dest.begin(),dest.begin()+take*record,0);
  for(size_t i=0;i<take;i++){const char* p=source.data()+i*24;char* q=dest.data()+i*record;for(int c=0;c<3;c++){double v=get<float>(p+c*4);if(!std::isfinite(v))stop("PLY contains nonfinite XYZ");if(start==0&&i==0)origin[c]=std::floor(v/1000.0)*1000.0;double index=std::round((v-origin[c])/scale);if(index<INT32_MIN||index>INT32_MAX)stop("LAS coordinate overflow; increase scale");set<int32_t>(q+c*4,(int32_t)index);double stored=index*scale+origin[c];lo[c]=std::min(lo[c],stored);hi[c]=std::max(hi[c],stored);}
   int32_t intensity=get<int32_t>(p+12),sem=get<int32_t>(p+16),instance=get<int32_t>(p+20);if(sem<0||sem>8)stop("Unexpected DALES semantic class outside 0..8");hist[sem]++;imin=std::min(imin,(double)intensity);imax=std::max(imax,(double)intensity);set<uint16_t>(q+12,(uint16_t)std::max(0,std::min(65535,intensity)));q[14]=9;q[15]=1;set<int32_t>(q+20,sem);set<int32_t>(q+24,instance);set<int32_t>(q+28,intensity);set<double>(q+32,(double)(start+i+1));
  }out.write(dest.data(),take*record);if(!out)stop("LAS write failed");
 }
 char trailing;if(in.get(trailing))stop("Unexpected trailing PLY payload");
 for(int c=0;c<3;c++){set<double>(h.data()+131+c*8,scale);set<double>(h.data()+155+c*8,origin[c]);set<double>(h.data()+179+c*16,hi[c]);set<double>(h.data()+187+c*16,lo[c]);}out.seekp(0);out.write(h.data(),h.size());out.close();if(!out)stop("LAS header commit failed");
 NumericVector classes(hist.begin(),hist.end());classes.names()=CharacterVector::create("0","1","2","3","4","5","6","7","8");
 return List::create(_["points"]=(double)n,_["semantic_counts"]=classes,_["intensity_range"]=NumericVector::create(imin,imax),_["scale"]=scale,_["synthetic_return_metadata"]="1 of 1 (PLY contains no returns)",_["crs"]="unspecified; original local XYZ retained");
END_RCPP}
namespace dales {
struct Cloud {const NumericMatrix& x;Cloud(const NumericMatrix& x_):x(x_){}inline size_t kdtree_get_point_count()const{return x.nrow();}inline double kdtree_get_pt(size_t i,size_t c)const{return x(i,c);}template<class B>bool kdtree_get_bbox(B&)const{return false;}};
using Metric=nanoflann::L2_Simple_Adaptor<double,Cloud>;using Tree=nanoflann::KDTreeSingleIndexAdaptor<Metric,Cloud,3,size_t>;
}
extern "C" SEXP pn_dales_geometry(SEXP xyz_,SEXP k_,SEXP threads_){BEGIN_RCPP
 NumericMatrix xyz(xyz_);int n=xyz.nrow(),k=as<int>(k_),threads=as<int>(threads_);if(xyz.ncol()!=3||n<1||k<3||k>4096||threads<1)stop("Invalid geometry shape/k/threads");for(double v:xyz)if(!std::isfinite(v))stop("Nonfinite geometry coordinates");k=std::min(k,n);dales::Cloud cloud(xyz);dales::Tree tree(3,cloud,nanoflann::KDTreeSingleIndexAdaptorParams(16));tree.buildIndex();NumericMatrix result(n,7);double* out=REAL(result);
 #pragma omp parallel num_threads(threads)
 {std::vector<size_t> idx(k);std::vector<double> distances(k);
  #pragma omp for schedule(static)
  for(int i=0;i<n;i++){
   double query[3]={xyz(i,0),xyz(i,1),xyz(i,2)};size_t found=tree.knnSearch(query,k,idx.data(),distances.data());out[i+4*n]=found;out[i+5*n]=found?std::sqrt(distances[found-1]):0;
   if(found<3)continue;
   Eigen::Vector3d mean=Eigen::Vector3d::Zero();for(size_t j=0;j<found;j++)for(int c=0;c<3;c++)mean[c]+=xyz(idx[j],c)-query[c];mean/=found;
   Eigen::Matrix3d cov=Eigen::Matrix3d::Zero();for(size_t j=0;j<found;j++){Eigen::Vector3d d;for(int c=0;c<3;c++)d[c]=xyz(idx[j],c)-query[c]-mean[c];cov.selfadjointView<Eigen::Lower>().rankUpdate(d);}cov/=double(found-1);cov=cov.selfadjointView<Eigen::Lower>();
   Eigen::SelfAdjointEigenSolver<Eigen::Matrix3d> solver;solver.computeDirect(cov,Eigen::ComputeEigenvectors);if(solver.info()!=Eigen::Success)continue;auto values=solver.eigenvalues();double largest=std::max(0.0,values[2]),smallest=std::max(0.0,values[0]);if(largest<=1e-14||cov.trace()<1e-14)continue;
   out[i]=std::max(0.0,std::min(1.0,(largest-smallest)/largest));
   if(values[1]-values[0]<=1e-10*largest)continue;
   auto normal=solver.eigenvectors().col(0).eval();if(normal[2]<0 || (std::abs(normal[2])<1e-12 && normal[normal.cwiseAbs().maxCoeff()==std::abs(normal[0])?0:1]<0))normal=-normal;
   for(int c=0;c<3;c++)out[i+(c+1)*n]=normal[c];out[i+6*n]=1;
  }
 }
 Rcpp::checkUserInterrupt();colnames(result)=CharacterVector::create("Anisotropy","Nx","Ny","Nz","NeighborCount","NeighborRadius","NormalValid");return result;
END_RCPP}

extern "C" SEXP pn_dales_crop_indices(SEXP xyz_,SEXP centers_,SEXP radius_){BEGIN_RCPP
 NumericMatrix xyz(xyz_),centers(centers_);double radius=as<double>(radius_);if(xyz.ncol()!=3||centers.ncol()!=2||!std::isfinite(radius)||radius<=0)stop("invalid crop coordinates/radius");
 dales::Cloud cloud(xyz);using Tree2=nanoflann::KDTreeSingleIndexAdaptor<dales::Metric,dales::Cloud,2,size_t>;Tree2 tree(2,cloud,nanoflann::KDTreeSingleIndexAdaptorParams(16));tree.buildIndex();List out(centers.nrow());
 for(int i=0;i<centers.nrow();i++){Rcpp::checkUserInterrupt();double query[2]={centers(i,0),centers(i,1)};std::vector<nanoflann::ResultItem<size_t,double>> found;tree.radiusSearch(query,radius*radius,found,nanoflann::SearchParameters(0,false));IntegerVector indices(found.size());for(size_t j=0;j<found.size();j++)indices[j]=found[j].first+1;out[i]=indices;}
 return out;
END_RCPP}

// Persistent exact 3-D kNN index used by the cloudweaveR forest
// sampler.  Keeping one index per spatial cell avoids rebuilding a kd-tree for
// every freshly drawn crop while still returning deterministic source indices.
namespace forest_knn {
struct Cloud {
 std::vector<double> xyz;size_t n;
 explicit Cloud(const NumericMatrix& value):xyz((size_t)value.nrow()*3),n(value.nrow()){
  for(size_t i=0;i<n;i++)for(size_t c=0;c<3;c++)xyz[i*3+c]=(double)(float)value(i,c);
 }
 inline size_t kdtree_get_point_count()const{return n;}
 inline double kdtree_get_pt(size_t i,size_t c)const{return xyz[i*3+c];}
 template<class B>bool kdtree_get_bbox(B&)const{return false;}
};
using Metric=nanoflann::L2_Simple_Adaptor<double,Cloud>;
using Tree=nanoflann::KDTreeSingleIndexAdaptor<Metric,Cloud,3,size_t>;
struct Index {
 Cloud cloud;Tree tree;
 explicit Index(const NumericMatrix& xyz):cloud(xyz),tree(3,cloud,nanoflann::KDTreeSingleIndexAdaptorParams(16)){tree.buildIndex();}
};
}
extern "C" SEXP pn_forest_knn_index(SEXP xyz_){BEGIN_RCPP
 NumericMatrix xyz(xyz_);if(xyz.ncol()!=3||xyz.nrow()<1)stop("forest kNN index requires a nonempty N x 3 matrix");
 for(double value:xyz)if(!std::isfinite(value))stop("forest kNN index received nonfinite coordinates");
 XPtr<forest_knn::Index> index(new forest_knn::Index(xyz),true);return index;
END_RCPP}
extern "C" SEXP pn_forest_knn_coordinates(SEXP index_){BEGIN_RCPP
 XPtr<forest_knn::Index> index(index_);NumericMatrix out(index->cloud.n,3);
 for(size_t i=0;i<index->cloud.n;i++)for(size_t c=0;c<3;c++)out(i,c)=index->cloud.xyz[i*3+c];return out;
END_RCPP}
extern "C" SEXP pn_forest_knn_query(SEXP index_,SEXP center_,SEXP k_){BEGIN_RCPP
 XPtr<forest_knn::Index> index(index_);int center=as<int>(center_)-1,k=as<int>(k_);
 if(center<0||(size_t)center>=index->cloud.n||k<1)stop("invalid forest kNN center or point budget");
 k=std::min<int>(k,index->cloud.n);std::vector<size_t> ids(k);std::vector<double> distances(k);
 double query[3]={index->cloud.xyz[(size_t)center*3],index->cloud.xyz[(size_t)center*3+1],index->cloud.xyz[(size_t)center*3+2]};
 size_t found=cloudweaver::exact_knn(index->tree,query,k,ids.data(),distances.data());IntegerVector out(found);
 for(size_t i=0;i<found;i++)out[i]=(int)ids[i]+1;return out;
END_RCPP}
extern "C" SEXP pn_forest_knn_query_xyz(SEXP index_,SEXP query_,SEXP k_){BEGIN_RCPP
 XPtr<forest_knn::Index> index(index_);
 int k=as<int>(k_);
 if(Rf_isMatrix(query_)) {
  NumericMatrix queries(query_);
  if(queries.ncol()!=3 || k!=1) stop("Matrix kNN queries require XYZ and k=1");
  IntegerVector nearest(queries.nrow());
  for(int i=0;i<queries.nrow();++i) {
   if(i%65536==0) checkUserInterrupt();
   double point[3]={queries(i,0),queries(i,1),queries(i,2)};
   for(double value:point) if(!std::isfinite(value)) stop("Nonfinite kNN query");
   size_t id; double distance;
   if(!cloudweaver::exact_knn(index->tree,point,1,&id,&distance)) stop("No representative found");
   nearest[i]=static_cast<int>(id)+1;
  }
  return nearest;
 }
 NumericVector point(query_);
 if(point.size()!=3||k<1)stop("forest kNN query requires a finite xyz point and positive point budget");
 double query[3]={point[0],point[1],point[2]};for(double value:query)if(!std::isfinite(value))stop("forest kNN query received nonfinite coordinates");
 k=std::min<int>(k,index->cloud.n);std::vector<size_t> ids(k);std::vector<double> distances(k);
 size_t found=cloudweaver::exact_knn(index->tree,query,k,ids.data(),distances.data());IntegerVector out(found);
 for(size_t i=0;i<found;i++)out[i]=(int)ids[i]+1;return out;
END_RCPP}

// cloudweaveR prediction uses the nearest input point to every point on a regular
// three-dimensional grid as a crop centre.  Generate the centres against the
// persistent forest index so R never has to materialize the (potentially much
// larger) grid-coordinate matrix.
extern "C" SEXP pn_cloudweaver_prediction_centers(SEXP index_,SEXP step_){BEGIN_RCPP
 XPtr<forest_knn::Index> index(index_);double step=as<double>(step_);
 if(!std::isfinite(step)||step<=0)stop("cloudweaveR prediction-grid step must be positive");
 double lo[3]={std::numeric_limits<double>::infinity(),std::numeric_limits<double>::infinity(),std::numeric_limits<double>::infinity()};
 double hi[3]={-std::numeric_limits<double>::infinity(),-std::numeric_limits<double>::infinity(),-std::numeric_limits<double>::infinity()};
 for(size_t i=0;i<index->cloud.n;i++)for(int c=0;c<3;c++){double v=index->cloud.xyz[i*3+c];lo[c]=std::min(lo[c],v);hi[c]=std::max(hi[c],v);}
 uint64_t count[3];for(int c=0;c<3;c++){float start=(float)lo[c],width=(float)step,stop_value=(float)hi[c]+width;count[c]=(uint64_t)std::ceil(((double)stop_value-(double)start)/(double)width);if(count[c]<1||count[c]>10000000ULL)stop("cloudweaveR prediction grid exceeds supported dimensions");}
 if(count[0]>UINT64_MAX/count[1]||count[0]*count[1]>UINT64_MAX/count[2]||count[0]*count[1]*count[2]>1000000000ULL)stop("cloudweaveR prediction grid is too large");
 std::vector<size_t> centres;centres.reserve(std::min<uint64_t>(index->cloud.n,count[0]*count[1]*count[2]));
 size_t id;double distance,query[3];uint64_t visited=0;
 for(uint64_t a=0;a<count[0];a++)for(uint64_t b=0;b<count[1];b++)for(uint64_t c=0;c<count[2];c++){
  // Match numpy's float32 prediction grid used by cloudweaveR.
  query[0]=(double)(float)((float)lo[0]+(float)a*(float)step);
  query[1]=(double)(float)((float)lo[1]+(float)b*(float)step);
  query[2]=(double)(float)((float)lo[2]+(float)c*(float)step);
  index->tree.knnSearch(query,1,&id,&distance);centres.push_back(id);
  if((++visited%65536)==0)Rcpp::checkUserInterrupt();
 }
 std::sort(centres.begin(),centres.end());centres.erase(std::unique(centres.begin(),centres.end()),centres.end());
 IntegerVector out(centres.size());for(size_t i=0;i<centres.size();i++){if(centres[i]>(size_t)INT_MAX-1)stop("cloudweaveR centre index exceeds R integer range");out[i]=(int)centres[i]+1;}return out;
END_RCPP}

namespace cloudweaver_acc {
struct Accumulator {
 size_t n;int k;std::vector<float> scores;std::vector<uint32_t> votes;
 Accumulator(size_t points,int classes):n(points),k(classes),scores(points*(size_t)classes,0),votes(points,0){}
};
}
extern "C" SEXP pn_cloudweaver_acc_init(SEXP points_,SEXP classes_){BEGIN_RCPP
 double points=as<double>(points_);int classes=as<int>(classes_);
 if(points<1||points!=std::floor(points)||points>(double)INT_MAX||classes<2||classes>256)stop("Invalid cloudweaveR accumulator dimensions");
 XPtr<cloudweaver_acc::Accumulator> value(new cloudweaver_acc::Accumulator((size_t)points,classes),true);return value;
END_RCPP}
extern "C" SEXP pn_cloudweaver_acc_add(SEXP accumulator_,SEXP ids_,SEXP probabilities_){BEGIN_RCPP
 XPtr<cloudweaver_acc::Accumulator> accumulator(accumulator_);IntegerVector ids(ids_);NumericMatrix p(probabilities_);
 if(p.nrow()!=ids.size()||p.ncol()!=accumulator->k)stop("cloudweaveR accumulator shape mismatch");
 for(R_xlen_t i=0;i<ids.size();i++){
  int id=ids[i]-1;if(id<0||(size_t)id>=accumulator->n)stop("cloudweaveR accumulator point index is out of range");
  for(int c=0;c<accumulator->k;c++){double value=p(i,c);if(!std::isfinite(value)||value<0||value>1.00001)stop("Invalid cloudweaveR class probability");accumulator->scores[(size_t)id*accumulator->k+c]+=(float)value;}
  if(accumulator->votes[id]==UINT32_MAX)stop("cloudweaveR vote count overflow");accumulator->votes[id]++;
 }
 return wrap(true);
END_RCPP}
extern "C" SEXP pn_cloudweaver_acc_uncovered(SEXP accumulator_){BEGIN_RCPP
 XPtr<cloudweaver_acc::Accumulator> accumulator(accumulator_);for(size_t i=0;i<accumulator->n;i++)if(!accumulator->votes[i])return wrap((int)i+1);return R_NilValue;
END_RCPP}
extern "C" SEXP pn_cloudweaver_acc_finish(SEXP accumulator_,SEXP foliage_class_){BEGIN_RCPP
 XPtr<cloudweaver_acc::Accumulator> accumulator(accumulator_);int foliage=as<int>(foliage_class_);
 if(foliage<0||foliage>=accumulator->k)stop("Invalid foliage class index");
 IntegerVector label(accumulator->n);NumericVector confidence(accumulator->n),foliage_probability(accumulator->n);
 uint32_t minimum=UINT32_MAX,maximum=0;long double total=0;
 for(size_t i=0;i<accumulator->n;i++){
  uint32_t votes=accumulator->votes[i];if(!votes)stop("cloudweaveR prediction left uncovered voxels");minimum=std::min(minimum,votes);maximum=std::max(maximum,votes);total+=votes;
  const float* row=accumulator->scores.data()+i*accumulator->k;int best=0;for(int c=1;c<accumulator->k;c++)if(row[c]>row[best])best=c;
  label[i]=best;confidence[i]=row[best]/votes;foliage_probability[i]=row[foliage]/votes;
 }
 return List::create(_["label"]=label,_["confidence"]=confidence,_["foliage_probability"]=foliage_probability,_["minimum_votes"]=(double)minimum,_["mean_votes"]=(double)(total/accumulator->n),_["maximum_votes"]=(double)maximum);
END_RCPP}

#include <unordered_map>
extern "C" SEXP pn_dales_ground_grid(SEXP xyz_,SEXP ground_,SEXP resolution_){BEGIN_RCPP
 NumericMatrix xyz(xyz_);LogicalVector ground(ground_);double res=as<double>(resolution_);if(xyz.ncol()!=3||ground.size()!=xyz.nrow()||res<=0)stop("invalid ground grid");std::unordered_map<uint64_t,int> cells;
 for(int i=0;i<xyz.nrow();i++)if(ground[i]==TRUE){double xx=std::floor(xyz(i,0)/res),yy=std::floor(xyz(i,1)/res);if(xx<INT32_MIN||xx>INT32_MAX||yy<INT32_MIN||yy>INT32_MAX)stop("ground cell index overflow");uint64_t key=((uint64_t)(uint32_t)(int32_t)xx<<32)|(uint32_t)(int32_t)yy;auto it=cells.find(key);if(it==cells.end())cells.emplace(key,i);else if(xyz(i,2)<xyz(it->second,2))it->second=i;}
 std::vector<int> indices;indices.reserve(cells.size());for(auto p:cells)indices.push_back(p.second+1);std::sort(indices.begin(),indices.end());return wrap(indices);
END_RCPP}
