#define LANTERN_TYPES_IMPL
#include <lantern/types.h>
#include <torch/csrc/autograd/custom_function.h>
#ifdef PN_CUDA
#include <c10/cuda/CUDAGuard.h>
#include <c10/cuda/CUDAStream.h>
#include <c10/cuda/CUDAException.h>
void launch_scale(const float*,float*,int64_t,cudaStream_t);
torch::Tensor scale_cuda(torch::Tensor x){auto y=torch::empty_like(x);launch_scale(x.data_ptr<float>(),y.data_ptr<float>(),x.numel(),c10::cuda::getCurrentCUDAStream(x.get_device())); C10_CUDA_KERNEL_LAUNCH_CHECK();return y;}
#endif
using torch::Tensor;
class Scale: public torch::autograd::Function<Scale> {
 public:
 static Tensor forward(torch::autograd::AutogradContext*,Tensor x) {
  TORCH_CHECK(x.scalar_type()==torch::kFloat32 && x.is_contiguous(),"scale requires contiguous float32");
#ifdef PN_CUDA
  if(x.is_cuda()) { c10::cuda::CUDAGuard guard(x.device()); return scale_cuda(x); }
#endif
  TORCH_CHECK(!x.is_cuda(),"backend built without CUDA"); return x*2;
 }
 static torch::autograd::variable_list backward(torch::autograd::AutogradContext*,torch::autograd::variable_list g) {return {g[0]*2};}
};

#ifdef PN_CUDA
void launch_group(const float*, const int64_t*, float*, int*, int, int, int, int, cudaStream_t);
void launch_fps(const float*,const int64_t*,int64_t*,float*,int,int,int,cudaStream_t);
void launch_search(const float*,const float*,const int64_t*,const int64_t*,int64_t*,int,int,int,int,float,bool,cudaStream_t);
#endif
static void xyz_check(Tensor x){TORCH_CHECK(x.dim()==3 && x.size(2)==3 && x.size(0)>0 && x.size(1)>0 && x.scalar_type()==torch::kFloat32 && x.is_contiguous(),"xyz must be contiguous float32 B,N,3 with positive B,N");}
static void lengths_check(Tensor l,Tensor x,int n){TORCH_CHECK(l.device()==x.device() && l.scalar_type()==torch::kInt64 && l.is_contiguous() && l.dim()==1 && l.size(0)==x.size(0),"lengths must be contiguous int64 B on xyz device"); TORCH_CHECK(l.min().item<int64_t>()>=0 && l.max().item<int64_t>()<=n,"lengths outside padded extent");}
static Tensor fps(Tensor x,Tensor lengths,int m){
 xyz_check(x); lengths_check(lengths,x,x.size(1)); TORCH_CHECK(m>0,"sample count must be positive");
 torch::NoGradGuard no_grad; int B=x.size(0),N=x.size(1);
 auto out=torch::full({B,m},-1,x.options().dtype(torch::kInt64)); auto temp=torch::full({B,N},1e10,x.options());
#ifdef PN_CUDA
 if(x.is_cuda()){c10::cuda::CUDAGuard guard(x.device());launch_fps(x.data_ptr<float>(),lengths.data_ptr<int64_t>(),out.data_ptr<int64_t>(),temp.data_ptr<float>(),B,N,m,c10::cuda::getCurrentCUDAStream(x.get_device()));C10_CUDA_KERNEL_LAUNCH_CHECK();return out;}
#endif
 TORCH_CHECK(!x.is_cuda(),"CUDA backend not compiled");
 auto p=x.data_ptr<float>();auto l=lengths.data_ptr<int64_t>();auto o=out.data_ptr<int64_t>();auto t=temp.data_ptr<float>();
 for(int b=0;b<B;b++){int old=0;for(int j=0;j<std::min<int64_t>(m,l[b]);j++){o[b*m+j]=old;float best=-1;int next=0; for(int i=0;i<l[b];i++){float dist=0;for(int c=0;c<3;c++){float z=p[(b*N+i)*3+c]-p[(b*N+old)*3+c];dist+=z*z;}float v=t[b*N+i]=std::min(t[b*N+i],dist);if(v>best){best=v;next=i;}}old=next;}}
 return out;
}
static Tensor search(Tensor x,Tensor q,Tensor lengths,Tensor qlengths,int k,double radius,bool nearest){
 xyz_check(x);xyz_check(q);TORCH_CHECK(x.device()==q.device() && x.size(0)==q.size(0),"query batch/device mismatch");
 lengths_check(lengths,x,x.size(1));lengths_check(qlengths,q,q.size(1));TORCH_CHECK(k>0 && (nearest?k<=32:std::isfinite(radius)&&radius>0),"invalid k or radius (nearest k<=32)");
 torch::NoGradGuard no_grad;int B=x.size(0),N=x.size(1),M=q.size(1);auto out=torch::full({B,M,k},-1,x.options().dtype(torch::kInt64));
#ifdef PN_CUDA
 if(x.is_cuda()){c10::cuda::CUDAGuard guard(x.device());launch_search(x.data_ptr<float>(),q.data_ptr<float>(),lengths.data_ptr<int64_t>(),qlengths.data_ptr<int64_t>(),out.data_ptr<int64_t>(),B,N,M,k,radius,nearest,c10::cuda::getCurrentCUDAStream(x.get_device()));C10_CUDA_KERNEL_LAUNCH_CHECK();return out;}
#endif
 TORCH_CHECK(!x.is_cuda(),"CUDA backend not compiled");auto p=x.data_ptr<float>();auto v=q.data_ptr<float>();auto l=lengths.data_ptr<int64_t>();auto ql=qlengths.data_ptr<int64_t>();auto o=out.data_ptr<int64_t>();float r2=float(radius)*float(radius);
 for(int b=0;b<B;b++)for(int j=0;j<ql[b];j++){
  auto dst=o+(b*M+j)*k;std::vector<float> ds(k,INFINITY);int found=0;
  for(int i=0;i<l[b];i++){float d2=0;for(int c=0;c<3;c++){float z=p[(b*N+i)*3+c]-v[(b*M+j)*3+c];d2+=z*z;}
   if(nearest){for(int t=0;t<k;t++)if(d2<ds[t]){for(int h=k-1;h>t;h--){ds[h]=ds[h-1];dst[h]=dst[h-1];}ds[t]=d2;dst[t]=i;break;}}
   else if(d2<r2){if(!found)std::fill(dst,dst+k,i);dst[found++]=i;if(found==k)break;}
  }
 }
 return out;
}
static Tensor group(Tensor f,Tensor idx){
 TORCH_CHECK(f.dim()==3 && f.size(2)>0 && f.is_floating_point() && f.is_contiguous(),"features must be contiguous floating B,C,N");
 TORCH_CHECK(idx.dim()==3 && idx.size(0)==f.size(0) && idx.scalar_type()==torch::kInt64 && idx.device()==f.device() && idx.is_contiguous(),"indices must be contiguous int64 B,M,K on feature device");
#ifdef PN_CUDA
 // Fuse inference gather, padding and index checking. Keep ATen's autograd
 // path for training and its general shape/dtype support for other callers.
 const int64_t slots = idx.size(1) * idx.size(2);
 if (f.is_cuda() && f.scalar_type()==torch::kFloat32 &&
     !(torch::GradMode::is_enabled() && f.requires_grad()) &&
     f.size(0)>0 && f.size(0)<=65535 && f.size(1)>0 && f.size(1)<=65535 &&
     f.size(2)<=INT_MAX && slots>0 && slots<=INT_MAX) {
   c10::cuda::CUDAGuard guard(f.device());
   auto out=torch::empty({f.size(0),f.size(1),idx.size(1),idx.size(2)},f.options());
   auto invalid=torch::zeros({},f.options().dtype(torch::kInt32));
   launch_group(f.data_ptr<float>(),idx.data_ptr<int64_t>(),out.data_ptr<float>(),
                invalid.data_ptr<int>(),f.size(0),f.size(1),f.size(2),slots,
                c10::cuda::getCurrentCUDAStream(f.get_device()));
   C10_CUDA_KERNEL_LAUNCH_CHECK();
   TORCH_CHECK(invalid.item<int>()==0,"index outside feature extent");
   return out;
 }
#endif
 TORCH_CHECK(idx.numel()==0 || (idx.min().item<int64_t>()>=-1 && idx.max().item<int64_t>()<f.size(2)),"index outside feature extent");
 auto flat=idx.clamp_min(0).reshape({f.size(0),1,-1}).expand({f.size(0),f.size(1),-1});
 auto out=f.gather(2,flat).reshape({f.size(0),f.size(1),idx.size(1),idx.size(2)});
 return out*idx.ge(0).unsqueeze(1).to(f.scalar_type());
}

static Tensor nondefault_stream_proof(Tensor x){
#ifdef PN_CUDA
 TORCH_CHECK(x.is_cuda(),"nondefault stream proof requires CUDA");c10::cuda::CUDAGuard device(x.device());
 auto current=c10::cuda::getCurrentCUDAStream(x.get_device());auto alternate=c10::cuda::getStreamFromPool(false,x.get_device());
 cudaEvent_t ready;C10_CUDA_CHECK(cudaEventCreateWithFlags(&ready,cudaEventDisableTiming));C10_CUDA_CHECK(cudaEventRecord(ready,current));C10_CUDA_CHECK(cudaStreamWaitEvent(alternate,ready,0));C10_CUDA_CHECK(cudaEventDestroy(ready));
 c10::cuda::CUDAStreamGuard stream_guard(alternate);auto y=Scale::apply(x);alternate.synchronize();return y;
#else
 TORCH_CHECK(false,"CUDA backend not compiled");
#endif
}
static thread_local std::string error_message;
#ifdef _WIN32
#define PN_API extern "C" __declspec(dllexport)
#else
#define PN_API extern "C"
#endif
PN_API const char* pn_error(){return error_message.c_str();}
PN_API void* pn_invoke(int op,void* a,void* b,void* c,void* d,int k,double r){
 try { auto aa=from_raw::Tensor(a);auto bb=from_raw::Tensor(b);auto cc=from_raw::Tensor(c);auto dd=from_raw::Tensor(d);
 Tensor out;
 if(op==0)out=Scale::apply(aa);
 else if(op==1)out=fps(aa,bb,k);
 else if(op==2 || op==3)out=search(aa,bb,cc,dd,k,r,op==3);
 else if(op==4)out=group(aa,bb);
 else if(op==6)out=nondefault_stream_proof(aa);
 else if(op==7){
#ifdef PN_CUDA
  TORCH_CHECK(aa.is_cuda(),"GPU compatibility check requires a CUDA tensor");
  c10::cuda::CUDAGuard guard(aa.device());cudaDeviceProp props;int runtime=0,driver=0;
  C10_CUDA_CHECK(cudaGetDeviceProperties(&props,aa.get_device()));
  C10_CUDA_CHECK(cudaRuntimeGetVersion(&runtime));C10_CUDA_CHECK(cudaDriverGetVersion(&driver));
  out=torch::tensor({int64_t(props.major),int64_t(props.minor),int64_t(runtime),int64_t(driver)},torch::TensorOptions().dtype(torch::kInt64).device(torch::kCPU));
#else
  TORCH_CHECK(false,"CUDA backend not compiled; install the CUDA Windows binary");
#endif
 }
 else TORCH_CHECK(false,"Unknown operation");
 return make_raw::Tensor(out);
 }
 catch(const std::exception& e){error_message=e.what();} catch(...){error_message="Unknown native error";}
 return nullptr;
}
