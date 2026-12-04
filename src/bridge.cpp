#include <Rcpp.h>
#define TORCH_IMPL
#define IMPORT_TORCH
#include <torch.h>
#include <R_ext/Rdynload.h>
#ifdef _WIN32
#include <windows.h>
#else
#include <dlfcn.h>
#endif
using call_t=void*(*)(int,void*,void*,void*,void*,int,double);
using err_t=const char*(*)();
static call_t invoke=nullptr;
static err_t last_error=nullptr;
extern "C" SEXP pn_load(SEXP path) {
 BEGIN_RCPP
 std::string s=Rcpp::as<std::string>(path);
#ifdef _WIN32
 int n=MultiByteToWideChar(CP_UTF8,0,s.c_str(),-1,nullptr,0);
 std::wstring w(n,0); MultiByteToWideChar(CP_UTF8,0,s.c_str(),-1,&w[0],n);
 auto h=LoadLibraryExW(w.c_str(),nullptr,LOAD_WITH_ALTERED_SEARCH_PATH);
 if(!h) Rcpp::stop("Cannot load native DLL (Windows error %d); check matching LibTorch and DLL dependencies",GetLastError());
 invoke=(call_t)GetProcAddress(h,"pn_invoke"); last_error=(err_t)GetProcAddress(h,"pn_error");
#else
 auto h=dlopen(s.c_str(),RTLD_NOW|RTLD_LOCAL);
 if(!h) Rcpp::stop(dlerror());
 invoke=(call_t)dlsym(h,"pn_invoke"); last_error=(err_t)dlsym(h,"pn_error");
#endif
 if(!invoke||!last_error) Rcpp::stop("Native backend has incompatible ABI");
 return Rcpp::wrap(true);
 END_RCPP
}
extern "C" SEXP pn_call(SEXP op,SEXP a,SEXP b,SEXP c,SEXP d,SEXP k,SEXP radius) {
 BEGIN_RCPP
 if(!invoke) Rcpp::stop("Native backend not loaded; run pointnext_native_load(path)");
 torch::Tensor aa(a),bb(b),cc(c),dd(d);
 void* result=invoke(Rcpp::as<int>(op),aa.get(),bb.get(),cc.get(),dd.get(),Rcpp::as<int>(k),Rcpp::as<double>(radius));
 if(!result) Rcpp::stop("Native backend: %s",last_error());
 return torch::Tensor(result);
 END_RCPP
}
extern "C" SEXP pn_dales_ground_grid(SEXP,SEXP,SEXP);extern "C" SEXP pn_dales_crop_indices(SEXP,SEXP,SEXP);extern "C" SEXP pn_dales_convert(SEXP,SEXP,SEXP);extern "C" SEXP pn_dales_geometry(SEXP,SEXP,SEXP);extern "C" SEXP pn_forest_knn_index(SEXP);extern "C" SEXP pn_forest_knn_coordinates(SEXP);extern "C" SEXP pn_forest_knn_query(SEXP,SEXP,SEXP);extern "C" SEXP pn_forest_knn_query_xyz(SEXP,SEXP,SEXP);extern "C" SEXP pn_scansect_prediction_centers(SEXP,SEXP);extern "C" SEXP pn_scansect_acc_init(SEXP,SEXP);extern "C" SEXP pn_scansect_acc_add(SEXP,SEXP,SEXP);extern "C" SEXP pn_scansect_acc_uncovered(SEXP);extern "C" SEXP pn_scansect_acc_finish(SEXP,SEXP);extern "C" SEXP pn_clock();extern "C" SEXP pn_memory();extern "C" SEXP pn_las_info(SEXP);extern "C" SEXP pn_las_read(SEXP,SEXP,SEXP);extern "C" SEXP pn_acc_init(SEXP,SEXP,SEXP);extern "C" SEXP pn_acc_add(SEXP,SEXP,SEXP,SEXP,SEXP);extern "C" SEXP pn_acc_read(SEXP,SEXP,SEXP,SEXP);
extern "C" SEXP pn_spatial_context(SEXP,SEXP,SEXP,SEXP,SEXP,SEXP);
extern "C" SEXP pn_las_append_label(SEXP,SEXP,SEXP);
extern "C" SEXP pn_las_materialize(SEXP);
extern "C" SEXP pn_voxel_sample(SEXP,SEXP,SEXP);
extern "C" SEXP pn_scansect_voxel_sample(SEXP,SEXP,SEXP,SEXP);
extern "C" SEXP pn_scansect_voxel_lookup(SEXP,SEXP,SEXP,SEXP,SEXP,SEXP,SEXP);
extern "C" SEXP pn_ivf_keep(SEXP,SEXP,SEXP);
extern "C" SEXP pn_balanced_geometry(SEXP,SEXP,SEXP,SEXP,SEXP,SEXP);
extern "C" SEXP pn_metric_geometry(SEXP,SEXP,SEXP,SEXP,SEXP);
extern "C" SEXP pn_ground_candidates(SEXP,SEXP,SEXP,SEXP,SEXP);
extern "C" SEXP pn_ground_tin(SEXP,SEXP);
extern "C" SEXP pn_ground_interpolate(SEXP,SEXP,SEXP);
extern "C" SEXP pn_float32(SEXP);
extern "C" SEXP pn_scansect_center(SEXP);
extern "C" SEXP pn_pack_forest_crops(SEXP, SEXP, SEXP, SEXP, SEXP, SEXP);
extern "C" SEXP pn_scansect_csf(SEXP,SEXP);
extern "C" SEXP pn_foliage_graph(SEXP,SEXP,SEXP,SEXP,SEXP,SEXP,SEXP,SEXP);
extern "C" SEXP pn_spatial_cache_create(SEXP,SEXP);
extern "C" SEXP pn_spatial_cache_stats(SEXP);
extern "C" SEXP pn_spatial_cache_rows(SEXP,SEXP,SEXP,SEXP);
extern "C" SEXP pn_spatial_context_cached(SEXP,SEXP,SEXP,SEXP,SEXP,SEXP);
extern "C" SEXP pn_spatial_pack(SEXP,SEXP,SEXP);
extern "C" SEXP pn_spatial_write(SEXP,SEXP,SEXP,SEXP);
extern "C" SEXP pn_spatial_write_at(SEXP,SEXP,SEXP,SEXP,SEXP);
static const R_CallMethodDef entries[]={{"pn_spatial_write_at",(DL_FUNC)&pn_spatial_write_at,5},{"pn_spatial_cache_create",(DL_FUNC)&pn_spatial_cache_create,2},{"pn_spatial_cache_stats",(DL_FUNC)&pn_spatial_cache_stats,1},{"pn_spatial_cache_rows",(DL_FUNC)&pn_spatial_cache_rows,4},{"pn_spatial_context_cached",(DL_FUNC)&pn_spatial_context_cached,6},{"pn_spatial_pack",(DL_FUNC)&pn_spatial_pack,3},{"pn_spatial_write",(DL_FUNC)&pn_spatial_write,4},{"pn_foliage_graph",(DL_FUNC)&pn_foliage_graph,8},{"pn_scansect_csf",(DL_FUNC)&pn_scansect_csf,2},{"pn_ground_candidates",(DL_FUNC)&pn_ground_candidates,5},{"pn_ground_tin",(DL_FUNC)&pn_ground_tin,2},{"pn_ground_interpolate",(DL_FUNC)&pn_ground_interpolate,3},{"pn_float32",(DL_FUNC)&pn_float32,1},{"pn_pack_forest_crops",(DL_FUNC)&pn_pack_forest_crops,6},{"pn_scansect_center",(DL_FUNC)&pn_scansect_center,1},{"pn_metric_geometry",(DL_FUNC)&pn_metric_geometry,5},{"pn_balanced_geometry",(DL_FUNC)&pn_balanced_geometry,6},{"pn_ivf_keep",(DL_FUNC)&pn_ivf_keep,3},{"pn_voxel_sample",(DL_FUNC)&pn_voxel_sample,3},{"pn_scansect_voxel_sample",(DL_FUNC)&pn_scansect_voxel_sample,4},{"pn_scansect_voxel_lookup",(DL_FUNC)&pn_scansect_voxel_lookup,7},{"pn_las_materialize",(DL_FUNC)&pn_las_materialize,1},{"pn_las_append_label",(DL_FUNC)&pn_las_append_label,3},{"pn_spatial_context",(DL_FUNC)&pn_spatial_context,6},{"pn_dales_ground_grid",(DL_FUNC)&pn_dales_ground_grid,3},{"pn_dales_crop_indices",(DL_FUNC)&pn_dales_crop_indices,3},{"pn_dales_convert",(DL_FUNC)&pn_dales_convert,3},{"pn_dales_geometry",(DL_FUNC)&pn_dales_geometry,3},{"pn_forest_knn_index",(DL_FUNC)&pn_forest_knn_index,1},{"pn_forest_knn_coordinates",(DL_FUNC)&pn_forest_knn_coordinates,1},{"pn_forest_knn_query",(DL_FUNC)&pn_forest_knn_query,3},{"pn_forest_knn_query_xyz",(DL_FUNC)&pn_forest_knn_query_xyz,3},{"pn_scansect_prediction_centers",(DL_FUNC)&pn_scansect_prediction_centers,2},{"pn_scansect_acc_init",(DL_FUNC)&pn_scansect_acc_init,2},{"pn_scansect_acc_add",(DL_FUNC)&pn_scansect_acc_add,3},{"pn_scansect_acc_uncovered",(DL_FUNC)&pn_scansect_acc_uncovered,1},{"pn_scansect_acc_finish",(DL_FUNC)&pn_scansect_acc_finish,2},{"pn_clock",(DL_FUNC)&pn_clock,0},{"pn_memory",(DL_FUNC)&pn_memory,0},{"pn_las_info",(DL_FUNC)&pn_las_info,1},{"pn_las_read",(DL_FUNC)&pn_las_read,3},{"pn_acc_init",(DL_FUNC)&pn_acc_init,3},{"pn_acc_add",(DL_FUNC)&pn_acc_add,5},{"pn_acc_read",(DL_FUNC)&pn_acc_read,4},{"pn_load",(DL_FUNC)&pn_load,1},{"pn_call",(DL_FUNC)&pn_call,7},{nullptr,nullptr,0}};
extern "C" void R_init_cloudweaverR(DllInfo* dll) {R_registerRoutines(dll,nullptr,entries,nullptr,nullptr); R_useDynamicSymbols(dll,static_cast<Rboolean>(0));}

