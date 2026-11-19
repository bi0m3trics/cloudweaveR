#include <Rcpp.h>
#include <array>
#include <unordered_map>
#include <queue>
#include <vector>
#include <cmath>
#include <limits>
#include <algorithm>

namespace {
struct Key {
  std::array<long long,3> p;
  bool operator==(const Key& other) const { return p==other.p; }
};
struct Hash {
  size_t operator()(const Key& key) const {
    size_t h=0;for(auto v:key.p)h^=std::hash<long long>{}(v)+0x9e3779b9+(h<<6)+(h>>2);return h;
  }
};
struct Visit {
  double distance;int label,node;
  bool operator>(const Visit& b) const {
    if(distance!=b.distance)return distance>b.distance;
    if(label!=b.label)return label>b.label;
    return node>b.node;
  }
};
}

// Foliage-only graph: Arbor's woody IDs and direct foliage assignments are fixed.
// One actual point represents each occupied voxel. No edges cross empty space
// farther than gap; competing tree labels follow minimum accumulated distance.
extern "C" SEXP pn_foliage_graph(SEXP xyz_,SEXP map_,SEXP reps_,SEXP labels_,
                                  SEXP distance_,SEXP voxel_,SEXP gap_,SEXP limit_) {
  BEGIN_RCPP
  Rcpp::NumericMatrix xyz(xyz_);Rcpp::IntegerVector map(map_),reps(reps_),labels(labels_);
  Rcpp::NumericVector initial(distance_);
  double voxel=Rcpp::as<double>(voxel_),gap=Rcpp::as<double>(gap_),limit=Rcpp::as<double>(limit_);
  int n=xyz.nrow(),m=reps.size();
  if(xyz.ncol()!=3||map.size()!=n||labels.size()!=n||initial.size()!=n||
     !std::isfinite(voxel)||voxel<=0||!std::isfinite(gap)||gap<voxel||gap>4*voxel||
     !std::isfinite(limit)||limit<=0)Rcpp::stop("Invalid foliage graph inputs or gap/voxel ratio (1 to 4 required)");
  const double infinity=std::numeric_limits<double>::infinity();
  std::vector<Key> keys(m);std::vector<std::array<double,3>> points(m);
  std::unordered_map<Key,int,Hash> index;index.reserve(m);
  std::vector<double> distance(m,infinity);std::vector<int> owner(m,0);
  std::vector<bool> fixed(m,false);
  for(int i=0;i<m;++i) {
    if(i%65536==0)Rcpp::checkUserInterrupt();
    int r=reps[i]-1;if(r<0||r>=n)Rcpp::stop("Invalid foliage representative");
    for(int k=0;k<3;++k) {
      double value=xyz(r,k),cell=std::floor(value/voxel);
      if(!std::isfinite(value)||std::abs(cell)>9e15)Rcpp::stop("Invalid foliage coordinate");
      points[i][k]=value;keys[i].p[k]=static_cast<long long>(cell);
    }
    if(!index.emplace(keys[i],i).second)Rcpp::stop("Duplicate foliage voxel representatives");
  }
  for(int i=0;i<n;++i) {
    if(i%65536==0)Rcpp::checkUserInterrupt();
    int j=map[i]-1;if(j<0||j>=m||labels[i]==NA_INTEGER||labels[i]<0)Rcpp::stop("Invalid foliage mapping or label");
    if(labels[i]==0)continue;
    if(!std::isfinite(initial[i])||initial[i]<0)Rcpp::stop("Invalid foliage seed distance");
    double d2=0;for(int k=0;k<3;++k){double d=xyz(i,k)-points[j][k];d2+=d*d;}
    double cost=initial[i]+std::sqrt(d2);
    if(cost>limit)continue;
    if(cost<distance[j]||(cost==distance[j]&&labels[i]<owner[j])) {
      distance[j]=cost;owner[j]=labels[i];fixed[j]=true;
    }
  }
  std::priority_queue<Visit,std::vector<Visit>,std::greater<Visit>> queue;
  for(int i=0;i<m;++i)if(fixed[i])queue.push({distance[i],owner[i],i});
  int reach=static_cast<int>(std::ceil(gap/voxel));double gap2=gap*gap;
  std::vector<std::array<int,3>> offsets;
  for(int x=-reach;x<=reach;++x)for(int y=-reach;y<=reach;++y)for(int z=-reach;z<=reach;++z)
    if(x||y||z)offsets.push_back({x,y,z});
  size_t visited=0;
  while(!queue.empty()) {
    Visit at=queue.top();queue.pop();
    if(at.distance!=distance[at.node]||at.label!=owner[at.node])continue;
    if(++visited%8192==0)Rcpp::checkUserInterrupt();
    for(const auto& offset:offsets) {
      Key key=keys[at.node];for(int k=0;k<3;++k)key.p[k]+=offset[k];
      auto found=index.find(key);if(found==index.end())continue;
      int j=found->second;if(fixed[j])continue;
      double d2=0;for(int k=0;k<3;++k){double d=points[at.node][k]-points[j][k];d2+=d*d;}
      if(d2>gap2)continue;
      double cost=at.distance+std::sqrt(d2);if(cost>limit)continue;
      if(cost<distance[j]||(cost==distance[j]&&at.label<owner[j])) {
        distance[j]=cost;owner[j]=at.label;queue.push({cost,at.label,j});
      }
    }
  }
  Rcpp::IntegerVector result(m);Rcpp::NumericVector path(m);
  for(int i=0;i<m;++i){result[i]=owner[i];path[i]=owner[i]?distance[i]:NA_REAL;}
  return Rcpp::List::create(Rcpp::_["treeID"]=result,Rcpp::_["distance"]=path);
  END_RCPP
}
