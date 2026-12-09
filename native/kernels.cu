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
// Keep crop coordinates in registers. Split distance storage across registers
// and shared memory so a 16k crop fits in one block without global writes.
template<int Items>
__global__ void cached_fps(const float* points, const int64_t* lengths,
                           int64_t* output, const float* initial,
                           int count, int samples) {
    constexpr int threads = 512;
    constexpr int half = Items / 2;
    const int batch = blockIdx.x;
    const int lane = threadIdx.x;
    const int length = lengths[batch];
    const int steps = min(length, samples);
    const int64_t base = int64_t(batch) * count;
    const float* xyz = points + 3 * base;
    float x[Items], y[Items], z[Items], upper_min[half];
    __shared__ float lower_min[half * threads];
    __shared__ float warp_best[threads / 32];
    __shared__ int warp_id[threads / 32], selected;
    if (lane == 0) selected = 0;
    #pragma unroll
    for (int s = 0; s < Items; ++s) {
        int i = lane + s * threads;
        if (i < length) {
            x[s] = xyz[3*i]; y[s] = xyz[3*i+1]; z[s] = xyz[3*i+2];
            if (s < half) lower_min[i] = initial[base+i];
            else upper_min[s-half] = initial[base+i];
        }
    }
    __syncthreads();
    for (int step = 0; step < steps; ++step) {
        const int old = selected;
        if (lane == 0) output[int64_t(batch)*samples + step] = old;
        const float cx=xyz[3*old], cy=xyz[3*old+1], cz=xyz[3*old+2];
        float best = -1;
        int id = 0;
        #pragma unroll
        for (int s = 0; s < Items; ++s) {
            int i = lane + s * threads;
            if (i < length) {
                float dx=x[s]-cx, dy=y[s]-cy, dz=z[s]-cz;
                float dist=dx*dx + dy*dy + dz*dz;
                float nearest;
                if (s < half) nearest = lower_min[i] = fminf(lower_min[i], dist);
                else nearest = upper_min[s-half] = fminf(upper_min[s-half], dist);
                if (nearest > best) {best=nearest; id=i;}
            }
        }
        // As in the reference, equal distances select the lowest point index.
        for (int stride=16; stride; stride/=2) {
            const float other=__shfl_down_sync(0xffffffff, best, stride);
            const int other_id=__shfl_down_sync(0xffffffff, id, stride);
            if (other>best || (other==best && other_id<id)) {best=other; id=other_id;}
        }
        if ((lane & 31)==0) {warp_best[lane/32]=best; warp_id[lane/32]=id;}
        __syncthreads();
        if (lane < 32) {
            best = lane < threads/32 ? warp_best[lane] : -1;
            id = lane < threads/32 ? warp_id[lane] : 0;
            for (int stride=16; stride; stride/=2) {
                float other=__shfl_down_sync(0xffffffff, best, stride);
                int other_id=__shfl_down_sync(0xffffffff, id, stride);
                if (other>best || (other==best && other_id<id)) {best=other; id=other_id;}
            }
            if (lane==0) selected=id;
        }
        __syncthreads();
    }
}

void launch_fps(const float* p,const int64_t* lengths,int64_t* out,float* tmp,
                int batches,int n,int samples,cudaStream_t stream) {
    if(n>16384 || n<1024) {
        fps_kernel<<<batches,256,0,stream>>>(p,lengths,out,tmp,n,samples);
    } else if(n<=2048) {
        cached_fps<4><<<batches,512,0,stream>>>(p,lengths,out,tmp,n,samples);
    } else if(n<=4096) {
        cached_fps<8><<<batches,512,0,stream>>>(p,lengths,out,tmp,n,samples);
    } else if(n<=8192) {
        cached_fps<16><<<batches,512,0,stream>>>(p,lengths,out,tmp,n,samples);
    } else {
        cached_fps<32><<<batches,512,0,stream>>>(p,lengths,out,tmp,n,samples);
    }
}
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

// Each block gathers a contiguous span of output slots for one feature channel.
__global__ void group_kernel(const float* features, const int64_t* indices,
                             float* output, int* invalid, int channels,
                             int points, int slots) {
    const int64_t slot = int64_t(blockIdx.x) * blockDim.x + threadIdx.x;
    if (slot >= slots) return;
    const int batch = blockIdx.z;
    const int64_t channel = int64_t(batch) * channels + blockIdx.y;
    const int64_t index = indices[int64_t(batch) * slots + slot];
    if (index < -1 || index >= points) {
        atomicExch(invalid, 1);
        return;
    }
    // Match gather(clamp_min(0)) multiplied by the padding mask, including NaNs.
    const float value = index < 0 ? features[channel * points] * 0.0f
                                  : features[channel * points + index];
    output[channel * slots + slot] = value;
}

void launch_group(const float* features, const int64_t* indices, float* output,
                  int* invalid, int batches, int channels, int points, int slots,
                  cudaStream_t stream) {
    constexpr int threads = 256;
    dim3 grid(1 + (slots - 1) / threads, channels, batches);
    group_kernel<<<grid, threads, 0, stream>>>(features, indices, output, invalid,
                                              channels, points, slots);
}
