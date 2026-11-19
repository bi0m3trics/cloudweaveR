#include <Rcpp.h>
#include <fstream>
#include <random>
#include <vector>
#include <cmath>
using namespace Rcpp;
// Disk-streamed uniform reservoir, bounded independently of cell density.
extern "C" SEXP pn_spatial_context(SEXP paths_,SEXP center_,SEXP radius_,SEXP capacity_,SEXP width_,SEXP seed_){BEGIN_RCPP
 CharacterVector paths(paths_);NumericVector center(center_);double radius=as<double>(radius_);int capacity=as<int>(capacity_),width=as<int>(width_);double seed=as<double>(seed_);
 if(center.size()!=2||!std::isfinite(center[0])||!std::isfinite(center[1])||!std::isfinite(radius)||radius<=0||capacity<1||width<5||!std::isfinite(seed)||seed<0)stop("invalid spatial reservoir arguments");
 std::mt19937_64 rng(static_cast<uint64_t>(seed));std::vector<double> pool(static_cast<size_t>(capacity)*width),row(width);uint64_t seen=0;
 for(auto name:paths){checkUserInterrupt();std::ifstream in(as<std::string>(name),std::ios::binary);if(!in)stop("cannot open context cell");
  while(in.read(reinterpret_cast<char*>(row.data()),width*sizeof(double))){double dx=row[1]-center[0],dy=row[2]-center[1];if(dx*dx+dy*dy>=radius*radius)continue;
   ++seen;uint64_t slot=seen<=static_cast<uint64_t>(capacity)?seen-1:std::uniform_int_distribution<uint64_t>(0,seen-1)(rng);
   if(slot<static_cast<uint64_t>(capacity))std::copy(row.begin(),row.end(),pool.begin()+slot*width);
   if(seen%65536==0)checkUserInterrupt();
  }
  if(in.gcount()!=0)stop("truncated context cell");
 }
 int n=static_cast<int>(std::min<uint64_t>(seen,capacity));NumericMatrix out(n,width);for(int i=0;i<n;i++)for(int j=0;j<width;j++)out(i,j)=pool[static_cast<size_t>(i)*width+j];return out;
END_RCPP}
