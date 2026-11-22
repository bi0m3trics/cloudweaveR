#include <Rcpp.h>
#include <fstream>
#include <filesystem>
#include <random>
#include <vector>
#include <list>
#include <unordered_map>
#include <cmath>
using namespace Rcpp;

// Run-local, byte-bounded LRU. Files are immutable committed spool cells.
// Oversized cells stream from disk rather than exceeding the cache budget.
struct SpoolCache {
  struct Entry {std::vector<double> data; std::list<std::string>::iterator age;};
  size_t limit, used=0, peak=0; int width;
  double hits=0, misses=0, bytes_read=0, bypasses=0;
  std::list<std::string> lru;
  std::unordered_map<std::string,Entry> cells;
  SpoolCache(int w,size_t budget):limit(budget),width(w){}
  const std::vector<double>* get(const std::string& path) {
    auto found=cells.find(path);
    if(found!=cells.end()) {++hits;lru.splice(lru.begin(),lru,found->second.age);return &found->second.data;}
    ++misses;
    std::ifstream in(std::filesystem::u8path(path),std::ios::binary|std::ios::ate);
    if(!in)stop("cannot open spool cell");
    auto end=in.tellg();if(end<0 || static_cast<uint64_t>(end)%(width*sizeof(double)))stop("truncated spool cell");
    size_t bytes=static_cast<size_t>(end);
    if(bytes>limit || limit==0){++bypasses;return nullptr;}
    while(used+bytes>limit && !lru.empty()) {
      auto old=cells.find(lru.back());used-=old->second.data.size()*sizeof(double);cells.erase(old);lru.pop_back();
    }
    std::vector<double> data(bytes/sizeof(double));in.seekg(0);
    if(bytes && !in.read(reinterpret_cast<char*>(data.data()),bytes))stop("spool cell read failed");
    bytes_read+=bytes;used+=bytes;peak=std::max(peak,used);lru.push_front(path);
    auto added=cells.emplace(path,Entry{std::move(data),lru.begin()});return &added.first->second.data;
  }
};
extern "C" SEXP pn_spatial_cache_create(SEXP width_,SEXP bytes_){BEGIN_RCPP
  int width=as<int>(width_);double bytes=as<double>(bytes_);
  if(width<5||!std::isfinite(bytes)||bytes<0||bytes>1e12)stop("invalid spool cache size");
  return XPtr<SpoolCache>(new SpoolCache(width,static_cast<size_t>(bytes)),true);
END_RCPP}
extern "C" SEXP pn_spatial_cache_stats(SEXP cache_){BEGIN_RCPP
  XPtr<SpoolCache> c(cache_);
  return List::create(_["hits"]=c->hits,_["misses"]=c->misses,_["disk_bytes_read"]=c->bytes_read,
    _["oversized_or_disabled_reads"]=c->bypasses,_["limit_bytes"]=double(c->limit),_["peak_bytes"]=double(c->peak));
END_RCPP}
extern "C" SEXP pn_spatial_cache_rows(SEXP cache_,SEXP path_,SEXP start_,SEXP count_){BEGIN_RCPP
  XPtr<SpoolCache> c(cache_);std::string path=as<std::string>(path_);double start=as<double>(start_);int count=as<int>(count_);
  if(!std::isfinite(start)||start<0||start!=std::floor(start)||count<1)stop("invalid core cell slice");
  const auto* data=c->get(path);std::vector<double> buffer;const double* ptr=nullptr;size_t n=0;
  if(data){size_t total=data->size()/c->width;n=start>=double(total)?0:std::min<size_t>(count,total-size_t(start));ptr=data->data()+std::min<size_t>(start,total)*c->width;}
  else {
    std::ifstream in(std::filesystem::u8path(path),std::ios::binary);if(!in)stop("cannot open core cell");
    in.seekg(static_cast<uint64_t>(start)*c->width*sizeof(double));buffer.resize(size_t(count)*c->width);
    in.read(reinterpret_cast<char*>(buffer.data()),buffer.size()*sizeof(double));size_t bytes=in.gcount();
    if(bytes%(c->width*sizeof(double)))stop("truncated core cell");
    c->bytes_read+=bytes;n=bytes/(c->width*sizeof(double));ptr=buffer.data();
  }
  NumericMatrix out(n,c->width);for(size_t i=0;i<n;i++)for(int j=0;j<c->width;j++)out(i,j)=ptr[i*c->width+j];return out;
END_RCPP}
extern "C" SEXP pn_spatial_context_cached(SEXP cache_,SEXP paths_,SEXP center_,SEXP radius_,SEXP capacity_,SEXP seed_){BEGIN_RCPP
  XPtr<SpoolCache> c(cache_);CharacterVector paths(paths_);NumericVector center(center_);
  double radius=as<double>(radius_),seed=as<double>(seed_);int capacity=as<int>(capacity_),width=c->width;
  if(center.size()!=2||!std::isfinite(center[0])||!std::isfinite(center[1])||!std::isfinite(radius)||radius<=0||capacity<1||!std::isfinite(seed)||seed<0)stop("invalid spatial reservoir arguments");
  std::mt19937_64 rng(static_cast<uint64_t>(seed));std::vector<double> pool(size_t(capacity)*width),row(width);uint64_t seen=0;
  auto visit=[&](const double* r){double dx=r[1]-center[0],dy=r[2]-center[1];if(dx*dx+dy*dy>=radius*radius)return;
    ++seen;uint64_t slot=seen<=uint64_t(capacity)?seen-1:std::uniform_int_distribution<uint64_t>(0,seen-1)(rng);
    if(slot<uint64_t(capacity))std::copy(r,r+width,pool.begin()+slot*width);
    if(seen%65536==0)checkUserInterrupt();
  };
  for(auto name:paths){checkUserInterrupt();std::string path=as<std::string>(name);const auto* data=c->get(path);
    if(data){for(size_t i=0;i<data->size();i+=width)visit(data->data()+i);}
    else {std::ifstream in(std::filesystem::u8path(path),std::ios::binary);if(!in)stop("cannot open context cell");
      while(in.read(reinterpret_cast<char*>(row.data()),width*sizeof(double))){c->bytes_read+=width*sizeof(double);visit(row.data());}
      if(in.gcount()!=0)stop("truncated context cell");
    }
  }
  int n=std::min<uint64_t>(seen,capacity);NumericMatrix out(n,width);
  for(int i=0;i<n;i++)for(int j=0;j<width;j++)out(i,j)=pool[size_t(i)*width+j];
  return out;
END_RCPP}

// Fill final R arrays directly. Centers are computed by R's colMeans so its
// accumulation/rounding is identical to the reference predictor.
extern "C" SEXP pn_spatial_pack(SEXP rows_,SEXP centers_,SEXP schema_){BEGIN_RCPP
  List rows(rows_),schema(schema_);NumericMatrix centers(centers_);int B=rows.size(),N=256;
  NumericVector mean=schema["center"],scale=schema["scale"];int C=mean.size();
  if(B<1||C<1||scale.size()!=C||centers.nrow()!=B||centers.ncol()!=3)stop("invalid packed batch schema");
  std::vector<int> coord(C,-1);
  if(schema.containsElementNamed("coordinate_channels")&&!Rf_isNull(schema["coordinate_channels"])) {
    IntegerVector channels=schema["coordinate_channels"];if(channels.size()!=0&&channels.size()!=3)stop("invalid coordinate channels");
    for(int j=0;j<channels.size();j++){if(channels[j]<1||channels[j]>C)stop("invalid coordinate channel");coord[channels[j]-1]=j;}
  }
  for(int i=0;i<B;i++){NumericMatrix r(rows[i]);if(r.nrow()<1||r.ncol()!=C+4)stop("invalid crop rows");N=std::max(N,r.nrow());}
  for(int j=0;j<C;j++)if(!std::isfinite(mean[j])||!std::isfinite(scale[j])||scale[j]<=0)stop("invalid feature normalization");
  NumericVector x(size_t(B)*N*3),f(size_t(B)*C*N);x.attr("dim")=IntegerVector::create(B,N,3);f.attr("dim")=IntegerVector::create(B,C,N);
  for(int i=0;i<B;i++){checkUserInterrupt();NumericMatrix r(rows[i]);
    for(int n=0;n<N;n++){int source=n<r.nrow()?n:0;double xyz[3];
      for(int j=0;j<3;j++){xyz[j]=r(source,j+1)-centers(i,j);if(!std::isfinite(xyz[j]))stop("invalid XYZ input");x[i+size_t(B)*(n+N*j)]=xyz[j];}
      for(int j=0;j<C;j++){double raw=r(source,j+4);if(!std::isfinite(raw))stop("invalid feature input");double value=coord[j]<0?raw:xyz[coord[j]];f[i+size_t(B)*(j+C*n)]=(value-mean[j])/scale[j];}
    }
  }
  return List::create(_["xyz"]=x,_["features"]=f);
END_RCPP}

// Write B,N,K output in place, avoiding per-crop probability matrices, cbind,
// transpose and another full double-array copy in R. Preserve row/vote order.
static SEXP write_spatial_batch(SEXP paths_,SEXP rows_,SEXP masks_,SEXP probabilities_,SEXP offsets_){
  CharacterVector paths(paths_);List rows(rows_),masks(masks_);NumericVector p(probabilities_);IntegerVector dims=p.attr("dim");
  NumericVector offsets;bool positioned=!Rf_isNull(offsets_);if(positioned)offsets=as<NumericVector>(offsets_);
  int B=rows.size();if(positioned&&offsets.size()!=B)stop("invalid contribution offsets");
  if(dims.size()!=3||dims[0]!=B||paths.size()!=B||masks.size()!=B)stop("invalid prediction batch shape");int N=dims[1],K=dims[2];
  for(int i=0;i<B;i++){checkUserInterrupt();NumericMatrix r(rows[i]);LogicalVector mask(masks[i]);if(r.nrow()>N||mask.size()!=r.nrow())stop("invalid prediction mask");
    std::vector<double> data;data.reserve(size_t(r.nrow())*(K+2));
    for(int n=0;n<r.nrow();n++){if(mask[n]==NA_LOGICAL)stop("missing supervision mask");if(!mask[n])continue;
      data.push_back(r(n,0));for(int k=0;k<K;k++){double value=p[i+size_t(B)*(n+N*k)];if(!std::isfinite(value)||value<0||value>1.00001)stop("invalid prediction probability");data.push_back(value);}data.push_back(1.0);
    }
    std::fstream out;auto path=std::filesystem::u8path(as<std::string>(paths[i]));
    if(positioned){if(!std::isfinite(offsets[i])||offsets[i]<0||offsets[i]!=std::floor(offsets[i]))stop("invalid contribution offset");out.open(path,std::ios::binary|std::ios::in|std::ios::out);out.seekp(static_cast<uint64_t>(offsets[i])*(K+2)*sizeof(double));}
    else out.open(path,std::ios::binary|std::ios::out|std::ios::app);
    if(!out)stop("cannot open prediction output");
    out.write(reinterpret_cast<char*>(data.data()),data.size()*sizeof(double));out.close();if(!out)stop("prediction write failed");
  }
  return R_NilValue;
}
extern "C" SEXP pn_spatial_write(SEXP paths,SEXP rows,SEXP masks,SEXP p){BEGIN_RCPP
  return write_spatial_batch(paths,rows,masks,p,R_NilValue);
END_RCPP}
extern "C" SEXP pn_spatial_write_at(SEXP paths,SEXP rows,SEXP masks,SEXP p,SEXP offsets){BEGIN_RCPP
  return write_spatial_batch(paths,rows,masks,p,offsets);
END_RCPP}
