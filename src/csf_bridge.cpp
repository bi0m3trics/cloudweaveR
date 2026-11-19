#include <Rcpp.h>
#include <omp.h>
#include "csf_vendor_prefix.h"
#include "csf117/CSF.h"
extern "C" SEXP pn_scansect_csf(SEXP points_,SEXP settings_){BEGIN_RCPP
 Rcpp::NumericMatrix p(points_);Rcpp::List settings(settings_);
 struct Workers {int previous;Workers(int n):previous(omp_get_max_threads()){if(n<1)Rcpp::stop("CSF threads must be positive");omp_set_num_threads(n);}~Workers(){omp_set_num_threads(previous);}} workers(Rcpp::as<int>(settings["threads"]));
 if(p.ncol()!=3||p.nrow()<3)Rcpp::stop("CSF requires finite N x 3 candidates");
 for(double x:p)if(!std::isfinite(x))Rcpp::stop("CSF candidate is nonfinite");
 CSF filter;filter.params.bSloopSmooth=Rcpp::as<bool>(settings["sloop_smooth"]);
 filter.params.class_threshold=Rcpp::as<double>(settings["class_threshold"]);
 filter.params.cloth_resolution=Rcpp::as<double>(settings["cloth_resolution"]);
 filter.params.rigidness=Rcpp::as<int>(settings["rigidness"]);
 filter.params.interations=Rcpp::as<int>(settings["iterations"]);
 filter.params.time_step=Rcpp::as<double>(settings["time_step"]);
 filter.setPointCloud(REAL(p),p.nrow());
 std::vector<int> ground,other;filter.do_filtering(ground,other,false);
 Rcpp::IntegerVector out(ground.size());for(size_t i=0;i<ground.size();i++)out[i]=ground[i]+1;
 return out;
 END_RCPP}
