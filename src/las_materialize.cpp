#include <Rcpp.h>
#include <cstring>
// rlas 1.9.5 compresses every ALTREP column to its first value when writing.
// Materialize ALTREP vectors so nonconstant compact sequences remain exact.
extern "C" SEXP pn_las_materialize(SEXP data) {BEGIN_RCPP
 Rcpp::List input(data),output(input.size());output.attr("names")=input.names();
 for(R_xlen_t i=0;i<input.size();i++) {
  SEXP value=input[i];
  if(!ALTREP(value)){output[i]=value;continue;}
  size_t width=0;
  switch(TYPEOF(value)){case REALSXP:width=sizeof(double);break;case INTSXP:case LGLSXP:width=sizeof(int);break;case RAWSXP:width=1;break;default:Rcpp::stop("Unsupported ALTREP LAS column type");}
  Rcpp::Shield<SEXP> ordinary(Rf_allocVector(TYPEOF(value),XLENGTH(value)));
  void* destination=nullptr;
  switch(TYPEOF(value)){case REALSXP:destination=REAL(ordinary);break;case INTSXP:destination=INTEGER(ordinary);break;case LGLSXP:destination=LOGICAL(ordinary);break;case RAWSXP:destination=RAW(ordinary);break;}
  std::memcpy(destination,DATAPTR_RO(value),(size_t)XLENGTH(value)*width);
  Rf_copyMostAttrib(value,ordinary);output[i]=ordinary;
 }
 return output;
END_RCPP}
