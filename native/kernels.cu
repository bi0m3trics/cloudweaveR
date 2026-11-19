#include <math_constants.h>
#include <cuda_runtime.h>
#include <stdint.h>
__global__ void scale_kernel(const float* x,float* y,int64_t n){int64_t i=blockIdx.x*(int64_t)blockDim.x+threadIdx.x;if(i<n)y[i]=2*x[i];}
void launch_scale(const float* x,float* y,int64_t n,cudaStream_t stream){if(n) scale_kernel<<<(n+255)/256,256,0,stream>>>(x,y,n);}

// Original baseline kernels; no upstream CUDA source is copied.
__global__ void fps_kernel(const float* p,const int64_t* lengths,int64_t* o,float* tmp,int N,int M){
 int b=blockIdx.x,t=threadIdx.x;int n=(int)lengths[b];int steps=n<M?n:M;
 __shared__ float bests[256];__shared__ int ids[256];__shared__ int old;
 if(t==0)old=0;__syncthreads();
 for(int j=0;j<steps;j++){
  if(t==0)o[b*M+j]=old;
  float best=-1;int next=0;
  for(int i=t;i<n;i+=256){float z0=p[(b*N+i)*3]-p[(b*N+old)*3],z1=p[(b*N+i)*3+1]-p[(b*N+old)*3+1],z2=p[(b*N+i)*3+2]-p[(b*N+old)*3+2];float d=z0*z0+z1*z1+z2*z2;float v=tmp[b*N+i]=fminf(tmp[b*N+i],d);if(v>best || (v==best && i<next)){best=v;next=i;}}
  bests[t]=best;ids[t]=next;__syncthreads();
  for(int stride=128;stride;stride/=2){if(t<stride && (bests[t+stride]>bests[t] || (bests[t+stride]==bests[t] && ids[t+stride]<ids[t]))){bests[t]=bests[t+stride];ids[t]=ids[t+stride];}__syncthreads();}
  if(t==0)old=ids[0];__syncthreads();
 }
}
void launch_fps(const float* p,const int64_t* l,int64_t* o,float* tmp,int B,int N,int M,cudaStream_t s){fps_kernel<<<B,256,0,s>>>(p,l,o,tmp,N,M);}
__global__ void search_kernel(const float* p,const float* q,const int64_t* lengths,const int64_t* qlengths,int64_t* o,int N,int M,int K,float radius,bool nearest){
 int b=blockIdx.y,j=blockIdx.x*blockDim.x+threadIdx.x;if(j>=qlengths[b])return;
 auto dst=o+((int64_t)b*M+j)*K;float ds[32];if(nearest)for(int k=0;k<K;k++)ds[k]=CUDART_INF_F;
 int found=0;float r2=radius*radius;
 for(int i=0;i<lengths[b];i++){
  float z0=p[(b*N+i)*3]-q[(b*M+j)*3],z1=p[(b*N+i)*3+1]-q[(b*M+j)*3+1],z2=p[(b*N+i)*3+2]-q[(b*M+j)*3+2];float d=z0*z0+z1*z1+z2*z2;
  if(nearest){for(int k=0;k<K;k++)if(d<ds[k]){for(int h=K-1;h>k;h--){ds[h]=ds[h-1];dst[h]=dst[h-1];}ds[k]=d;dst[k]=i;break;}}
  else if(d<r2){if(!found)for(int k=0;k<K;k++)dst[k]=i;dst[found++]=i;if(found==K)break;}
 }
}
void launch_search(const float* p,const float* q,const int64_t* l,const int64_t* ql,int64_t* o,int B,int N,int M,int K,float r,bool nearest,cudaStream_t s){search_kernel<<<dim3((M+127)/128,B),128,0,s>>>(p,q,l,ql,o,N,M,K,r,nearest);}
